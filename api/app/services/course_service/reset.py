"""Start a user's Course over for one language pair: their progress goes, cards stay."""
from sqlmodel import Session, select

from app.models.models import Exercise, TheoryCard, UserCourse, UserTheoryCard
from app.services.course_service.pin import new_generation


class NoNewCourse(Exception):
    """There is no newer generation ready for the user to start."""


def reset_progress(
    session: Session, *, user_id: int, native: str, learning: str, start_new: bool = False
) -> None:
    """Delete the user's deck rows (every generation) for the pair, with the exercises on them, and
    pin them to the newer generation that is ready; without one they start theirs again, or with
    ``start_new`` (they asked for the new course) nothing changes and ``NoNewCourse`` is raised."""
    ready = new_generation(session, user_id=user_id, native=native, learning=learning)
    if start_new and ready is None:
        raise NoNewCourse
    decks = session.exec(
        select(UserTheoryCard)
        .join(TheoryCard, TheoryCard.id == UserTheoryCard.theory_card_id)
        .where(
            UserTheoryCard.user_id == user_id,
            TheoryCard.native_language_code == native,
            TheoryCard.learning_language_code == learning,
        )
    ).all()
    deck_ids = [d.id for d in decks if d.id is not None]
    if deck_ids:
        for exercise in session.exec(
            select(Exercise).where(Exercise.user_theory_card_id.in_(deck_ids))  # type: ignore[attr-defined]
        ).all():
            session.delete(exercise)
        session.flush()
    for deck in decks:
        session.delete(deck)
    pin = session.exec(
        select(UserCourse).where(
            UserCourse.user_id == user_id,
            UserCourse.native_language_code == native,
            UserCourse.learning_language_code == learning,
        )
    ).first()
    if pin is not None and ready is not None:
        pin.generation = ready
        session.add(pin)
    session.commit()
