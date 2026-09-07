"""Account-creation rules shared by the auth endpoints."""

import uuid

from sqlmodel import Session, select

from app.core.exceptions import ValidationError
from app.models.models import Language, User

__all__ = [
    "ensure_valid_language_codes",
    "generate_unique_username",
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


def generate_unique_username(session: Session, email: str, fallback_prefix: str = "user") -> str:
    base_username = (email.split("@")[0] if email else fallback_prefix).replace(".", "_")[:30] or "user"
    username = base_username
    n = 0
    while session.exec(select(User).where(User.username == username)).first():
        n += 1
        username = f"{base_username}{n}" if n > 0 else f"{base_username}_{uuid.uuid4().hex[:8]}"
    return username
