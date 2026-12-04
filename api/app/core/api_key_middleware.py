"""
API key middleware for FastAPI.

When API_CLIENT_SECRET is set (e.g. in production), only requests that send
X-API-Key header matching the secret are allowed to protected paths.
Excluded: /, /health, /assets/*, and /api/v1/internal/llm-usage (its own
LFD_USAGE_KEY, for the learnfromdata platform). In development (ENVIRONMENT=development|dev|local)
the check is skipped so devs can use /docs and curl without the key.

For lemma-audio streaming (GET /api/v1/lemma-audio/{id}), the API key may also be
passed as `api_key` query param. This allows AVPlayer (audioplayers on iOS/macOS)
to load the URL, since it cannot send custom headers.
"""
import os
import re
import logging

from fastapi import Request, status
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware

from app.core.config import settings

logger = logging.getLogger(__name__)

# Paths that never require the API key (health checks, root, readiness, static assets, Sentry verification)
EXCLUDED_EXACT_PATHS = {"/", "/health", "/ready", "/sentry-debug", "/api/v1/internal/llm-usage"}
EXCLUDED_PREFIX_PATHS = ("/assets", "/api/v1/feedback")

# Paths where api_key may be provided via query param (for media players that can't send headers)
LEMMA_AUDIO_STREAM_PATTERN = re.compile(r"^/api/v1/lemma-audio/\d+$")


def _is_excluded_path(path: str) -> bool:
    if path in EXCLUDED_EXACT_PATHS:
        return True
    for prefix in EXCLUDED_PREFIX_PATHS:
        if path.startswith(prefix):
            return True
    return False


def _is_lemma_audio_stream(path: str) -> bool:
    """True if path is lemma-audio GET by ID (not /generate or /generate-for-concept)."""
    return bool(LEMMA_AUDIO_STREAM_PATTERN.match(path))


class APIKeyMiddleware(BaseHTTPMiddleware):
    """Reject requests to protected paths when X-API-Key does not match API_CLIENT_SECRET."""

    async def dispatch(self, request: Request, call_next):
        secret = (getattr(settings, "api_client_secret", "") or "").strip()
        if not secret:
            return await call_next(request)

        env = os.getenv("ENVIRONMENT", "production").lower()
        if env in ("development", "dev", "local"):
            return await call_next(request)

        path = request.url.path
        if _is_excluded_path(path):
            return await call_next(request)

        # OPTIONS = CORS preflight; browser doesn't send custom headers, so skip API key check
        if request.method == "OPTIONS":
            return await call_next(request)

        key = request.headers.get("X-API-Key", "").strip()
        if key == secret:
            return await call_next(request)

        # For lemma-audio streaming, allow api_key in query (AVPlayer can't send headers)
        if key == "" and _is_lemma_audio_stream(path):
            key = request.query_params.get("api_key", "").strip()
        if key == secret:
            return await call_next(request)

        logger.warning("API key check failed for path=%s", path)
        return JSONResponse(
            status_code=status.HTTP_403_FORBIDDEN,
            content={"detail": "Forbidden", "type": "InvalidOrMissingApiKey"},
        )
