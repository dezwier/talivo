"""Start a user's Course over for one language pair: their progress and generation pin go, cards stay."""
from sqlmodel import Session, select

from app.models.models import Exercise, TheoryCard, UserCourse, UserTheoryCard


def reset_progress(session: Session, *, user_id: int, native: str, learning: str) -> None:
    """Delete the user's deck rows (every generation) and pin for the pair, with the exercises on them."""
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
    for pin in session.exec(
        select(UserCourse).where(
            UserCourse.user_id == user_id,
            UserCourse.native_language_code == native,
            UserCourse.learning_language_code == learning,
        )
    ).all():
        session.delete(pin)
    session.commit()
