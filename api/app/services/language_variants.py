"""Which native–learning pairs are allowed: never one language twice, never two regional variants
of one language (languages.variant_group: en and us, pt and br, nd and nl, es and xl).

The app's pickers hide the same pairs (Language.canPairWith); here the API refuses them and the
jobs and the admin skip them."""

from __future__ import annotations

from collections.abc import Mapping

from sqlmodel import Session, select

from app.core.exceptions import ValidationError
from app.models.language import Language


def variant_groups(session: Session) -> dict[str, str]:
    """Language code -> its variant group, for the languages that have one."""
    rows = session.exec(
        select(Language.code, Language.variant_group).where(Language.variant_group.isnot(None))  # type: ignore[union-attr]
    ).all()
    return {str(code).lower(): str(group) for code, group in rows if group}


def pair_allowed(native: str, learning: str, groups: Mapping[str, str]) -> bool:
    """False for one language twice or two variants of one language."""
    n = (native or "").strip().lower()
    t = (learning or "").strip().lower()
    if n == t:
        return False
    group = groups.get(n)
    return not (group and group == groups.get(t))


def ensure_pair_allowed(session: Session, native: str, learning: str) -> None:
    """Raise a ValidationError (422) when a user may not have this pair; an empty learning
    language passes."""
    if not (learning or "").strip():
        return
    if (native or "").strip().lower() == learning.strip().lower():
        raise ValidationError("The learning language must differ from the native language")
    if not pair_allowed(native, learning, variant_groups(session)):
        raise ValidationError("The learning language is a variant of the native language")
