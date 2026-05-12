from __future__ import annotations


def normalize_ipa(value: str | None) -> str | None:
    if value is None:
        return None
    normalized = value.strip()
    if not normalized:
        return None

    normalized = normalized.lstrip("/[").rstrip("/]").strip()
    return normalized or None
