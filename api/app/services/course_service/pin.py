"""The catalog generation a user follows for a language pair."""
from typing import Optional

from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from sqlmodel import Session, select

from app.models.models import TheoryCard, UserCourse
from app.services.course_service.new_generation import reached_levels, ready_generation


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
    """The pair's latest generation that has a made card."""
    return session.exec(
        select(func.max(TheoryCard.generation)).where(
            TheoryCard.native_language_code == native,
            TheoryCard.learning_language_code == learning,
            TheoryCard.card_llm_model.is_not(None),  # type: ignore[union-attr]  # a made card
        )
    ).one()


def followed_generation(session: Session, *, user_id: int, native: str, learning: str) -> Optional[int]:
    """The generation the user is on or would start now, only read: their pinned one, except that
    without progress in it a newer ready one takes its place; without a pin the newest ready one,
    else the latest that has a card with content."""
    pinned = pinned_generation(session, user_id=user_id, native=native, learning=learning)
    if pinned is None:
        return ready_generation(
            session, native=native, learning=learning, levels=set()
        ) or latest_made_generation(session, native=native, learning=learning)
    if reached_levels(session, user_id=user_id, native=native, learning=learning, generation=pinned):
        return pinned
    return ready_generation(session, native=native, learning=learning, levels=set(), after=pinned) or pinned


def new_generation(session: Session, *, user_id: int, native: str, learning: str) -> Optional[int]:
    """A newer ready generation than the one the user has progress in: theirs to start or leave."""
    pinned = pinned_generation(session, user_id=user_id, native=native, learning=learning)
    if pinned is None:
        return None
    levels = reached_levels(session, user_id=user_id, native=native, learning=learning, generation=pinned)
    if not levels:
        return None  # they move by themselves (followed_generation)
    return ready_generation(session, native=native, learning=learning, levels=levels, after=pinned)


def move_unstarted(session: Session, *, user_id: int, native: str, learning: str) -> None:
    """Pin a learner without progress to the newer generation that is ready, if there is one."""
    pin = _pin(session, user_id, native, learning)
    if pin is None:
        return
    followed = followed_generation(session, user_id=user_id, native=native, learning=learning)
    if followed is not None and followed != pin.generation:
        pin.generation = followed
        session.add(pin)
        session.commit()


def course_generation(session: Session, *, user_id: int, native: str, learning: str) -> Optional[int]:
    """The user's pinned generation; without a pin, pin the one they start (``followed_generation``)."""
    pin = _pin(session, user_id, native, learning)
    if pin is not None:
        return pin.generation
    latest = followed_generation(session, user_id=user_id, native=native, learning=learning)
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
