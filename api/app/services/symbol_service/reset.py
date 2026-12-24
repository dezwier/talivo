"""Start a user's symbols of one language over: their deck goes, the content stays."""
from sqlmodel import Session, select

from app.models.models import Exercise, UserSymbolCard
from app.services.symbol_service.content import _code


def delete_symbol_cards(session: Session, *, user_id: int, language: str) -> int:
    """Delete the user's symbol cards of the language, the exercises on them first; returns how
    many exercises went. No commit."""
    cards = session.exec(
        select(UserSymbolCard).where(
            UserSymbolCard.user_id == user_id, UserSymbolCard.language_code == _code(language)
        )
    ).all()
    card_ids = [c.id for c in cards if c.id is not None]
    exercises = 0
    if card_ids:
        for exercise in session.exec(
            select(Exercise).where(Exercise.user_symbol_card_id.in_(card_ids))  # type: ignore[attr-defined]
        ).all():
            session.delete(exercise)
            exercises += 1
        session.flush()
    for card in cards:
        session.delete(card)
    return exercises


def reset_progress(session: Session, *, user_id: int, language: str) -> None:
    delete_symbol_cards(session, user_id=user_id, language=language)
    session.commit()
