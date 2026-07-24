"""Username validation helpers.

Usernames are embedded in on-disk profile image paths
(``assets/users/{username}.jpg``), so they must never contain path separators
or ``..`` segments.
"""
from __future__ import annotations

import re

# Letters, digits, underscore, hyphen, and dots; must start/end alphanumeric.
USERNAME_PATTERN = r"^[A-Za-z0-9](?:[A-Za-z0-9._-]{1,48}[A-Za-z0-9])?$"
_USERNAME_RE = re.compile(USERNAME_PATTERN)
_UNSAFE_USERNAME_CHARS_RE = re.compile(r"[^A-Za-z0-9_-]+")


def is_valid_username(username: str) -> bool:
    """Return True when username is safe for storage and filesystem paths."""
    if not isinstance(username, str):
        return False
    if ".." in username or "/" in username or "\\" in username:
        return False
    if len(username) < 3 or len(username) > 50:
        return False
    return _USERNAME_RE.fullmatch(username) is not None


def validate_username(username: str) -> str:
    """Return stripped username or raise ValueError when invalid."""
    cleaned = (username or "").strip()
    if not is_valid_username(cleaned):
        raise ValueError(
            "Username must be 3-50 characters and contain only letters, "
            "digits, underscores, hyphens, or dots (no path separators)."
        )
    return cleaned


def sanitize_username_base(raw: str, *, fallback: str = "user") -> str:
    """Reduce an email-local-part (or similar) to a filesystem-safe username base."""
    base = _UNSAFE_USERNAME_CHARS_RE.sub("_", (raw or "").strip())
    base = base.strip("._-")[:30]
    return base or fallback
