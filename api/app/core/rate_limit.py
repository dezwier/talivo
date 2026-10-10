"""
Rate limiting middleware for FastAPI.

When REDIS_URL is set, rate limits are stored in Redis so all API replicas
share the same limits. Otherwise uses in-memory limits (per-replica).
"""
from fastapi import Request, status
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware
from collections import defaultdict
from datetime import datetime, timedelta
from typing import Dict, Tuple, Any
import logging
import time

logger = logging.getLogger(__name__)

# Redis key prefix for rate limit counters
RATELIMIT_KEY_PREFIX = "rl:"


async def is_allowed_redis(
    redis_client: Any,
    key: str,
    max_requests: int,
    window_seconds: int,
) -> Tuple[bool, int]:
    """
    Check rate limit using Redis (fixed window). Shared across all API replicas.
    Returns (is_allowed, remaining_requests).
    """
    window_id = int(time.time() // window_seconds)
    redis_key = f"{RATELIMIT_KEY_PREFIX}{key}:{window_seconds}:{window_id}"
    try:
        count = await redis_client.incr(redis_key)
        if count == 1:
            await redis_client.expire(redis_key, window_seconds + 10)
        if count > max_requests:
            await redis_client.decr(redis_key)
            return False, 0
        return True, max_requests - count
    except Exception as e:
        logger.warning("Redis rate limit check failed, allowing request: %s", e)
        return True, max_requests - 1


class RateLimiter:
    """Simple in-memory rate limiter using sliding window."""
    
    def __init__(self):
        # Store request timestamps per key: {key: [timestamp1, timestamp2, ...]}
        self._requests: Dict[str, list] = defaultdict(list)
        # Cleanup old entries periodically
        self._last_cleanup = datetime.now()
        self._cleanup_interval = timedelta(minutes=5)
    
    def _cleanup_old_entries(self, window_seconds: int):
        """Remove old entries that are outside the time window."""
        now = datetime.now()
        if now - self._last_cleanup < self._cleanup_interval:
            return
        
        cutoff = now - timedelta(seconds=window_seconds * 2)  # Keep 2x window for safety
        keys_to_remove = []
        
        for key, timestamps in self._requests.items():
            # Filter out old timestamps
            self._requests[key] = [ts for ts in timestamps if ts > cutoff]
            if not self._requests[key]:
                keys_to_remove.append(key)
        
        for key in keys_to_remove:
            del self._requests[key]
        
        self._last_cleanup = now
    
    def is_allowed(self, key: str, max_requests: int, window_seconds: int) -> Tuple[bool, int]:
        """
        Check if request is allowed.
        
        Args:
            key: Unique identifier for the rate limit (e.g., IP address or user ID)
            max_requests: Maximum number of requests allowed
            window_seconds: Time window in seconds
        
        Returns:
            Tuple of (is_allowed, remaining_requests)
        """
        now = datetime.now()
        cutoff = now - timedelta(seconds=window_seconds)
        
        # Cleanup old entries periodically
        self._cleanup_old_entries(window_seconds)
        
        # Get recent requests for this key
        timestamps = self._requests[key]
        
        # Filter to only recent requests within the window
        recent_requests = [ts for ts in timestamps if ts > cutoff]
        self._requests[key] = recent_requests
        
        # Check if limit exceeded
        if len(recent_requests) >= max_requests:
            return False, 0
        
        # Add current request
        recent_requests.append(now)
        self._requests[key] = recent_requests
        
        remaining = max_requests - len(recent_requests)
        return True, remaining


# Global rate limiter instance
_rate_limiter = RateLimiter()


def reset_rate_limiter_for_tests() -> None:
    """Clear in-memory limiter state for test isolation."""
    _rate_limiter._requests.clear()
    _rate_limiter._last_cleanup = datetime.now()


def get_rate_limit_key(request: Request) -> str:
    """Get a unique key for rate limiting based on request."""
    # Try to get user ID from Authorization header
    auth_header = request.headers.get("Authorization")
    if auth_header and auth_header.startswith("Bearer "):
        try:
            from app.core.security import verify_token
            token = auth_header.split(" ")[1]
            payload = verify_token(token)
            if payload and "sub" in payload:
                user_id = payload["sub"]
                return f"user:{user_id}"
        except (ValueError, IndexError, AttributeError):
            # If token verification fails, fall through to IP-based limiting
            pass
    
    # Fall back to IP address
    client_host = request.client.host if request.client else "unknown"
    return f"ip:{client_host}"


class RateLimitMiddleware(BaseHTTPMiddleware):
    """Rate limiting middleware for FastAPI."""
    
    def __init__(self, app, default_limit: int = 300, default_window: int = 60):
        """
        Initialize rate limiting middleware.
        
        Args:
            app: FastAPI application
            default_limit: Default requests per window
            default_window: Default window in seconds
        """
        super().__init__(app)
        self.default_limit = default_limit
        self.default_window = default_window
        
        # Rate limit rules per path pattern
        # Format: {path_pattern: (max_requests, window_seconds)}
        self.rules = {
            "/api/v1/lemma/generate": (300, 60),  # 300 per minute (lemma generation)
            "/api/v1/lemma/generate-batch": (300, 60),  # 300 per minute (batch workflow, dictionary generate)
            "/api/v1/concept-image/generate": (200, 60),  # 200 requests per minute (increased for image generation)
            "/api/v1/concept-image/generate-caption": (60, 60),  # 60 per minute (caption from image)
            "/api/v1/concept-image/generate-captions": (30, 60),  # 30 per minute (batch captions)
            "/api/v1/concept-image/upload": (200, 60),  # 200 requests per minute (increased for image uploads)
            "/api/v1/lemma/audio/generate": (30, 60),  # 30 requests per minute
            "/api/v1/grammar-breakdown": (60, 60),  # 60 per minute; daily quota enforced by endpoint
            "/api/v1/flashcards/export": (30, 60),  # 30 requests per minute
            "/api/v1/dictionary": (300, 60),  # 300 requests per minute (read-only, paginated, users may scroll through many pages)
            "/api/v1/feedback": (12, 60),  # 12 feedback submissions per minute per client key
        }
    
    def _bucket_for_path(self, path: str) -> Tuple[str, int, int]:
        """Return ``(bucket, max_requests, window_seconds)`` for ``path``.

        Each rule has its own bucket. The longest matching pattern wins so
        ``/concept-image/generate-captions`` is not counted as
        ``/concept-image/generate``.
        """
        if path in self.rules:
            limit, window = self.rules[path]
            return path, limit, window

        best_pattern: str | None = None
        best_limits: Tuple[int, int] | None = None
        for pattern, limits in self.rules.items():
            if not path.startswith(pattern):
                continue
            if best_pattern is None or len(pattern) > len(best_pattern):
                best_pattern = pattern
                best_limits = limits

        if best_pattern is not None and best_limits is not None:
            return best_pattern, best_limits[0], best_limits[1]
        return "default", self.default_limit, self.default_window
    
    async def dispatch(self, request: Request, call_next):
        # Skip rate limiting for health checks, readiness, and docs
        if request.url.path in ["/health", "/ready", "/docs", "/redoc", "/openapi.json"]:
            return await call_next(request)
        # Skip rate limiting for lightweight grammar-breakdown reads (no Gemini, no quota consumed)
        if request.url.path in (
            "/api/v1/grammar-breakdown/daily-quota",
            "/api/v1/concept-image/daily-quota",
        ):
            return await call_next(request)
        if request.url.path.startswith("/api/v1/grammar-breakdown/") and request.url.path.endswith("/exists"):
            return await call_next(request)
        if (
            request.url.path.startswith("/api/v1/grammar-breakdown/")
            and request.query_params.get("only_from_db", "").strip().lower() == "true"
        ):
            return await call_next(request)
        
        # Scope the counter to the matched rule. A single per-user counter made
        # every call (dictionary reads, card-setup polls) consume the stricter
        # budgets, so grammar breakdown (60/min) and feedback (12/min) returned
        # 429 after ordinary app traffic.
        identity = get_rate_limit_key(request)
        bucket, max_requests, window_seconds = self._bucket_for_path(request.url.path)
        key = f"{identity}|{bucket}"
        
        # Use Redis when available (shared across replicas), else in-memory
        redis_client = getattr(request.app.state, "redis_rate_limit", None)
        if redis_client is not None:
            is_allowed, remaining = await is_allowed_redis(
                redis_client, key, max_requests, window_seconds
            )
        else:
            is_allowed, remaining = _rate_limiter.is_allowed(key, max_requests, window_seconds)
        
        if getattr(request.app.state, "rate_limit_debug", False):
            logger.info(
                "Rate limit request key=%s path=%s remaining=%s",
                key,
                request.url.path,
                remaining,
            )

        if not is_allowed:
            logger.warning("Rate limit exceeded for %s on %s", key, request.url.path)
            return JSONResponse(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                content={
                    "detail": f"Rate limit exceeded. Maximum {max_requests} requests per {window_seconds} seconds.",
                    "retry_after": window_seconds
                },
                headers={
                    "X-RateLimit-Limit": str(max_requests),
                    "X-RateLimit-Remaining": "0",
                    "X-RateLimit-Reset": str(window_seconds),
                    "Retry-After": str(window_seconds)
                }
            )
        
        # Add rate limit headers to response
        response = await call_next(request)
        response.headers["X-RateLimit-Limit"] = str(max_requests)
        response.headers["X-RateLimit-Remaining"] = str(remaining)
        response.headers["X-RateLimit-Reset"] = str(window_seconds)
        
        return response
