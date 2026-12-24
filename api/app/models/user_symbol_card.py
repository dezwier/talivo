"""
A user's deck of script symbols (kana and the like) with the Leitner state, like UserTheoryCard.
"""
from datetime import datetime
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel


class UserSymbolCard(SQLModel, table=True):
    """One symbol in a user's deck. The symbol itself lives in a content file
    (app/services/symbol_service/content/); ``symbol_key`` is its stable id there."""

    __tablename__ = "user_symbol_card"
    __table_args__ = (
        UniqueConstraint("user_id", "language_code", "symbol_key", name="uq_user_symbol_card"),
        UniqueConstraint("user_id", "shared_key", name="uq_user_symbol_card_shared"),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    language_code: str = Field(foreign_key="languages.code", max_length=2, index=True)
    symbol_key: str = Field(max_length=64)
    # What the symbol is, whatever the language (``symbol_service.content.shared_key``): the same
    # letter with the same sound in another language is this card too. The language and key above
    # say where it was first learned.
    shared_key: Optional[str] = Field(default=None, max_length=200, index=True)
    created_time: datetime = Field(default_factory=datetime.utcnow)
    last_review_time: Optional[datetime] = None
    leitner_bin: int = Field(default=0)
    next_review_at: Optional[datetime] = Field(default=None, index=True)
    graduated_at: Optional[datetime] = None
