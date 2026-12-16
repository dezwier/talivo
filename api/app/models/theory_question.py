"""
One question in a theory card's bank (retired, never deleted, when the card is made again).
"""
from datetime import datetime
from typing import Any, Optional

from sqlalchemy import JSON, Column
from sqlmodel import Field, SQLModel


class TheoryQuestion(SQLModel, table=True):
    """A question of a theory card; type-specific fields live in ``payload``."""

    __tablename__ = "theory_question"

    id: Optional[int] = Field(default=None, primary_key=True)
    theory_card_id: int = Field(foreign_key="theory_card.id", index=True, ondelete="CASCADE")
    slug: str = Field(max_length=128)
    # mcq / match / order / close
    type: str = Field(max_length=16)
    # theory (recall the rule) or practice (apply it)
    kind: str = Field(max_length=16)
    prompt: str
    explain: str = Field(default="")
    payload: dict[str, Any] = Field(default_factory=dict, sa_column=Column(JSON, nullable=False))
    printable: bool = Field(default=False)
    sort_order: int = Field(default=0)
    llm_model: str = Field(max_length=128)
    time_inserted: datetime = Field(default_factory=datetime.utcnow)
    retired_at: Optional[datetime] = None
