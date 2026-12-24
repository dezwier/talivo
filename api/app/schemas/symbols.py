"""
Symbol schemas: a language's script characters as cards.
"""
from typing import Optional

from pydantic import BaseModel, Field


class SymbolStatusResponse(BaseModel):
    has_symbols: bool


class SymbolExampleResponse(BaseModel):
    """A word that uses the symbol; ``meaning`` is it in the native language, when known."""
    text: str
    romanization: str
    meaning: Optional[str] = None


class SymbolResponse(BaseModel):
    """One symbol with the user's state."""
    key: str
    symbol: str
    romanization: str
    label: Optional[str] = None
    # Its other case, shown beside it (Д of д); the symbol itself is what is drawn.
    also: Optional[str] = None
    # Its other shapes, for the back of its card (an Arabic letter's connected forms).
    forms: list[str] = Field(default_factory=list)
    # Other characters a drawing may be read as and still count.
    accept: list[str] = Field(default_factory=list)
    # No sound of its own: POST /symbols/audio answers 404.
    silent: bool = False
    example: Optional[SymbolExampleResponse] = None
    in_deck: bool
    leitner_bin: int
    graduated: bool
    due: bool


class SymbolGroupResponse(BaseModel):
    key: str
    kind: str
    symbols: list[SymbolResponse]


class SymbolDeckResponse(BaseModel):
    key: str
    name: str
    script_code: str
    groups: list[SymbolGroupResponse]


class SymbolBoardResponse(BaseModel):
    learning_language: str
    decks: list[SymbolDeckResponse]
    # The handwriting model that reads a drawing in this language (ML Kit Digital Ink tag);
    # null: none, the learner judges their own drawing.
    handwriting_model: Optional[str] = None
    # The Leitner settings the cards move by (as on GET /course).
    graduation_bin: int
    review_intervals_hours: list[int]
    review_interval_bin_8_plus_hours: int


class SymbolAudioRequest(BaseModel):
    learning_language: str = Field(max_length=2)
    key: str = Field(max_length=64)


class SymbolAudioResponse(BaseModel):
    """Where the clip of one symbol is served (made on first ask)."""
    url: str
