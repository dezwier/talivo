"""
Request-ID middleware.

Reads (or mints) an `X-Request-ID` per request, exposes it on the response,
binds it to a contextvar so log formatters and Sentry can attach it to events
they emit while the request is in flight.

Pure addition — no behavior change for clients other than the response header.
"""
from __future__ import annotations

import logging
import uuid
from contextvars import ContextVar
from typing import Optional

import sentry_sdk
from fastapi import Request
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.responses import Response

logger = logging.getLogger(__name__)

REQUEST_ID_HEADER = "X-Request-ID"

# Context-local current request id. Used by the JSON log formatter and any
# code that wants to attach the id without threading it through call sites.
_current_request_id: ContextVar[Optional[str]] = ContextVar(
    "request_id", default=None
)


def get_current_request_id() -> Optional[str]:
    """Return the current request's id, or None when called outside a request."""
    return _current_request_id.get()


class RequestIDMiddleware(BaseHTTPMiddleware):
    """Bind a request id to logs/Sentry and echo it back as a response header."""

    async def dispatch(self, request: Request, call_next) -> Response:
        incoming = request.headers.get(REQUEST_ID_HEADER, "").strip()
        request_id = incoming or uuid.uuid4().hex

        token = _current_request_id.set(request_id)
        try:
            with sentry_sdk.configure_scope() as scope:
                scope.set_tag("request_id", request_id)

            response = await call_next(request)
            response.headers[REQUEST_ID_HEADER] = request_id
            return response
        finally:
            _current_request_id.reset(token)
