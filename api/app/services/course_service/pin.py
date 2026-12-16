"""The catalog generation a user follows for a language pair."""
from typing import Optional

from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from sqlmodel import Session, select

from app.models.models import TheoryCard, UserCourse


def _pin(session: Session, user_id: int, native: str, learning: str) -> Optional[UserCourse]:
    return session.exec(
        select(UserCourse).where(
            UserCourse.user_id == user_id,
            UserCourse.native_language_code == native,
            UserCourse.learning_language_code == learning,
        )
    ).first()


def pinned_generation(session: Session, *, user_id: int, native: str, learning: str) -> Optional[int]:
    """The user's pinned generation, only read: no pin is created, nothing is committed."""
    pin = _pin(session, user_id, native, learning)
    return pin.generation if pin is not None else None


def latest_made_generation(session: Session, *, native: str, learning: str) -> Optional[int]:
    """The pair's latest generation that has a made card (the one a new learner is pinned to)."""
    return session.exec(
        select(func.max(TheoryCard.generation)).where(
            TheoryCard.native_language_code == native,
            TheoryCard.learning_language_code == learning,
            TheoryCard.card_llm_model.is_not(None),  # type: ignore[union-attr]  # a made card
        )
    ).one()


def course_generation(session: Session, *, user_id: int, native: str, learning: str) -> Optional[int]:
    """The user's pinned generation; without a pin, pin the latest one that has a card with content."""
    pin = _pin(session, user_id, native, learning)
    if pin is not None:
        return pin.generation
    latest = latest_made_generation(session, native=native, learning=learning)
    if latest is None:
        return None
    try:
        with session.begin_nested():  # a concurrent first request may insert the pin first
            session.add(
                UserCourse(
                    user_id=user_id, native_language_code=native,
                    learning_language_code=learning, generation=latest,
                )
            )
    except IntegrityError:
        existing = _pin(session, user_id, native, learning)
        if existing is None:
            raise
        return existing.generation
    session.commit()
    return latest
