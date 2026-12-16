"""The catalog generation a user follows for a language pair."""
from typing import Optional

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.models import TheoryCard, UserCourse


def course_generation(session: Session, *, user_id: int, native: str, learning: str) -> Optional[int]:
    """The user's pinned generation; without a pin, pin the latest one that has a card with content."""
    pin = session.exec(
        select(UserCourse).where(
            UserCourse.user_id == user_id,
            UserCourse.native_language_code == native,
            UserCourse.learning_language_code == learning,
        )
    ).first()
    if pin is not None:
        return pin.generation
    latest = session.exec(
        select(func.max(TheoryCard.generation)).where(
            TheoryCard.native_language_code == native,
            TheoryCard.learning_language_code == learning,
            TheoryCard.content.is_not(None),  # type: ignore[union-attr]
        )
    ).one()
    if latest is None:
        return None
    session.add(
        UserCourse(
            user_id=user_id, native_language_code=native, learning_language_code=learning,
            generation=latest,
        )
    )
    session.commit()
    return latest
