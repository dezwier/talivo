"""Account-creation rules shared by the auth endpoints."""

from sqlmodel import Session, select

from app.core.exceptions import ValidationError
from app.models.models import Language

__all__ = [
    "ensure_valid_language_codes",
]


def ensure_valid_language_codes(
    session: Session,
    lang_native: str,
    lang_learning: str,
) -> None:
    native_lang_row = session.exec(select(Language).where(Language.code == lang_native)).first()
    if not native_lang_row:
        raise ValidationError(f"Invalid language code: {lang_native}")
    if lang_learning:
        learning_lang_row = session.exec(select(Language).where(Language.code == lang_learning)).first()
        if not learning_lang_row:
            raise ValidationError(f"Invalid language code: {lang_learning}")
