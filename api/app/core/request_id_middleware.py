"""
Request-ID middleware.

Reads (or mints) an `X-Request-ID` per request, exposes it on the response,
binds it to a contextvar so log formatters and Sentry can attach it to events
they emit while the request is in flight.

Also records cheap duration logs and in-process json/assets counters.
"""
from __future__ import annotations

import logging
import time
import uuid
from contextvars import ContextVar
from typing import Optional

import sentry_sdk
from fastapi import Request
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.responses import Response

from app.core.request_metrics import hot_path_key, record_hot_path, record_request

logger = logging.getLogger(__name__)

REQUEST_ID_HEADER = "X-Request-ID"
_SKIP_PATHS = frozenset({"/health", "/ready"})
_SLOW_JSON_MS = 250

# Context-local current request id. Used by the JSON log formatter and any
# code that wants to attach the id without threading it through call sites.
_current_request_id: ContextVar[Optional[str]] = ContextVar(
    "request_id", default=None
)


def get_current_request_id() -> Optional[str]:
    """Return the current request's id, or None when called outside a request."""
    return _current_request_id.get()


def _request_kind(path: str) -> str:
    return "assets" if path.startswith("/assets") else "json"


class RequestIDMiddleware(BaseHTTPMiddleware):
    """Bind a request id to logs/Sentry, echo it, and log hot/slow request duration."""

    async def dispatch(self, request: Request, call_next) -> Response:
        incoming = request.headers.get(REQUEST_ID_HEADER, "").strip()
        request_id = incoming or uuid.uuid4().hex
        path = request.url.path
        token = _current_request_id.set(request_id)
        started = time.perf_counter()
        status_code = 500
        try:
            with sentry_sdk.configure_scope() as scope:
                scope.set_tag("request_id", request_id)

            response = await call_next(request)
            status_code = response.status_code
            response.headers[REQUEST_ID_HEADER] = request_id
            return response
        finally:
            duration_ms = int((time.perf_counter() - started) * 1000)
            if path not in _SKIP_PATHS:
                kind = _request_kind(path)
                record_request(kind)
                is_hot = hot_path_key(path) is not None
                if is_hot:
                    record_hot_path(path, duration_ms)
                should_log = kind == "json" and (is_hot or duration_ms >= _SLOW_JSON_MS)
                if should_log:
                    logger.info(
                        "http request path=%s status=%s duration_ms=%s kind=%s",
                        path,
                        status_code,
                        duration_ms,
                        kind,
                    )
            _current_request_id.reset(token)
