"""Moving a card or a deck to the other kind."""

from pydantic import BaseModel

from app.models.enums import CardKind


class MoveKindRequest(BaseModel):
    kind: CardKind
    # Answer what the move would do, and write nothing.
    dry_run: bool = False


class LeftDeck(BaseModel):
    """A deck of the old kind that moved cards are taken out of."""
    topic_id: int
    name: str
    cards: int


class MoveKindResponse(BaseModel):
    kind: CardKind
    moved_cards: int = 0
    # Cards taken out of the moved deck instead of moved with it.
    dropped_cards: int = 0
    # Those the mover can see; the others are only counted.
    left_decks: list[LeftDeck] = []
    hidden_left_decks: int = 0
