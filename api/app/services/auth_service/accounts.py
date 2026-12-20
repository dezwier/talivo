"""Account-creation rules shared by the auth endpoints."""

from sqlmodel import Session, select

from app.core.exceptions import ValidationError
from app.models.models import Language
from app.services.language_variants import ensure_pair_allowed

__all__ = [
    "ensure_can_be_native",
    "ensure_valid_language_codes",
]


def ensure_can_be_native(language: Language) -> None:
    """Ancient and fictional languages are for learning only: nobody speaks them natively."""
    if (language.category or "living") != "living":
        raise ValidationError(f"{language.name} can only be a learning language")


def ensure_valid_language_codes(
    session: Session,
    lang_native: str,
    lang_learning: str,
) -> None:
    native_lang_row = session.exec(select(Language).where(Language.code == lang_native)).first()
    if not native_lang_row:
        raise ValidationError(f"Invalid language code: {lang_native}")
    ensure_can_be_native(native_lang_row)
    if lang_learning:
        learning_lang_row = session.exec(select(Language).where(Language.code == lang_learning)).first()
        if not learning_lang_row:
            raise ValidationError(f"Invalid language code: {lang_learning}")
        ensure_pair_allowed(session, lang_native, lang_learning)
