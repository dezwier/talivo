"""Resolve which teaching languages are enabled for user selection."""
from __future__ import annotations

from sqlmodel import Session, select

from app.models.language import Language

MIN_ENABLED_LANGUAGE_COUNT = 2


def all_language_codes(session: Session) -> frozenset[str]:
    """All language codes in the catalog."""
    rows = session.exec(select(Language.code)).all()
    return frozenset(rows)


def get_enabled_language_codes(session: Session) -> frozenset[str]:
    """Enabled language codes (platform override or full catalog when unset)."""
    from app.services.platform_config import PlatformConfigKey, get_raw

    override = get_raw(PlatformConfigKey.ENABLED_LANGUAGE_CODES)
    all_codes = all_language_codes(session)
    if override is None:
        return all_codes
    enabled = frozenset(override) & all_codes
    if len(enabled) < MIN_ENABLED_LANGUAGE_COUNT <= len(all_codes):
        return all_codes
    return enabled


def normalize_enabled_language_codes(codes: list[str]) -> list[str]:
    """Dedupe, lowercase, and sort language codes."""
    normalized = sorted({code.strip().lower() for code in codes if code and code.strip()})
    if len(normalized) < MIN_ENABLED_LANGUAGE_COUNT:
        raise ValueError(
            f"At least {MIN_ENABLED_LANGUAGE_COUNT} languages must stay enabled"
        )
    return normalized


def validate_enabled_language_codes(session: Session, codes: list[str]) -> list[str]:
    """Validate and normalize an enabled-language override list."""
    normalized = normalize_enabled_language_codes(codes)
    known = all_language_codes(session)
    unknown = [code for code in normalized if code not in known]
    if unknown:
        raise ValueError(f"Unknown language code(s): {', '.join(unknown)}")
    return normalized


def assert_language_enabled(session: Session, code: str, *, field: str) -> str:
    """Raise ValueError when [code] is not enabled for user selection."""
    normalized = code.strip().lower()
    if not normalized:
        raise ValueError(f"{field} is required")
    enabled = get_enabled_language_codes(session)
    if normalized not in enabled:
        raise ValueError(f"Language is not enabled: {normalized}")
    return normalized
