"""
Append-only grammar quiz attempt events.
"""
from datetime import datetime
from typing import Optional

from sqlmodel import Field, SQLModel


class UserGrammarQuestion(SQLModel, table=True):
    """One row per user attempt at a grammar_question."""

    __tablename__ = "user_grammar_question"

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    grammar_question_id: int = Field(foreign_key="grammar_question.id", index=True)
    succeeded: bool
    liked: bool = Field(default=False)
    disliked: bool = Field(default=False)
    answered_at: datetime = Field(default_factory=datetime.utcnow, index=True)
