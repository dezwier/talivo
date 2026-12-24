"""A user's cards of a language's symbols. A card is kept by what the symbol is
(``content.shared_key``), so one learned in another language that writes the same sound the same
way is the card here too."""
from sqlalchemy import or_
from sqlmodel import Session, select

from app.models.models import UserSymbolCard
from app.services.symbol_service.content import _code, shared_keys


def cards_by_key(session: Session, user_id: int, language: str) -> dict[str, UserSymbolCard]:
    """Symbol key of ``language`` -> the user's card of it: the card of the same symbol in any
    language, else one stored under this language and key (a symbol whose sound was edited since)."""
    language = _code(language)
    shared = shared_keys(language)
    rows = session.exec(
        select(UserSymbolCard).where(
            UserSymbolCard.user_id == user_id,
            or_(
                UserSymbolCard.shared_key.in_(set(shared.values())),  # type: ignore[union-attr]
                UserSymbolCard.language_code == language,
            ),
        )
    ).all()
    by_shared = {row.shared_key: row for row in rows if row.shared_key}
    own = {row.symbol_key: row for row in rows if row.language_code == language}
    found: dict[str, UserSymbolCard] = {}
    for key, identity in shared.items():
        card = by_shared.get(identity) or own.get(key)
        if card is not None:
            found[key] = card
    return found
