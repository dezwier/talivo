"""
API key middleware for FastAPI.

When API_CLIENT_SECRET is set (e.g. in production), only requests that send
X-API-Key header matching the secret are allowed to protected paths.
Excluded: /, /health, /assets/*. In development (ENVIRONMENT=development|dev|local)
the check is skipped so devs can use /docs and curl without the key.
"""
import os
import logging

from fastapi import Request, status
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware

from app.core.config import settings

logger = logging.getLogger(__name__)

# Paths that never require the API key (health checks, root, static assets)
EXCLUDED_EXACT_PATHS = {"/", "/health"}


def _is_excluded_path(path: str) -> bool:
    if path in EXCLUDED_EXACT_PATHS:
        return True
    if path.startswith("/assets"):
        return True
    return False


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
        if key != secret:
            logger.warning(f"API key check failed for path={path}")
            return JSONResponse(
                status_code=status.HTTP_403_FORBIDDEN,
                content={"detail": "Forbidden", "type": "InvalidOrMissingApiKey"},
            )

        return await call_next(request)
