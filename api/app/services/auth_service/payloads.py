"""Pure normalisation of third-party identity-token payloads."""

from typing import Any

from app.core.exceptions import AuthenticationError

__all__ = [
    "parse_apple_id_payload",
    "parse_google_id_payload",
]


def parse_google_id_payload(payload: dict[str, Any]) -> tuple[str, str]:
    """Return normalized (sub, email) from Google ID payload."""
    sub = (payload.get("sub") or "").strip()
    email = (payload.get("email") or "").strip().lower()
    if not sub:
        raise AuthenticationError("Invalid Google token")
    return sub, email


def parse_apple_id_payload(
    payload: dict[str, Any],
    fallback_email: str | None = None,
) -> tuple[str, str]:
    """Return normalized (sub, email) from Apple ID payload."""
    sub = (payload.get("sub") or "").strip()
    email_from_token = (payload.get("email") or "").strip().lower()
    email = email_from_token or (fallback_email or "").strip().lower()
    if not sub:
        raise AuthenticationError("Invalid Apple token")
    return sub, email
