"""Start a user's symbols of one language over: their deck goes, the content stays. A symbol
another language has too starts over there as well: it is one card."""
from sqlmodel import Session, select

from app.models.models import Exercise, UserSymbolCard
from app.services.symbol_service.content import _code
from app.services.symbol_service.progress import cards_by_key


def delete_symbol_cards(session: Session, *, user_id: int, language: str) -> int:
    """Delete the user's symbol cards of the language, the exercises on them first; returns how
    many exercises went. No commit."""
    language = _code(language)
    cards = {c.id: c for c in cards_by_key(session, user_id, language).values()}
    for card in session.exec(  # and cards of symbols the language no longer has
        select(UserSymbolCard).where(UserSymbolCard.user_id == user_id, UserSymbolCard.language_code == language)
    ).all():
        cards[card.id] = card
    cards = list(cards.values())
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
