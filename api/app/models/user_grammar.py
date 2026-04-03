"""
Per-user state for a localized grammar article (read time, favorite).
"""
from datetime import datetime
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel


class UserGrammar(SQLModel, table=True):
    """One row per (user, grammar_article): cumulative read time and favorite."""

    __tablename__ = "user_grammar"
    __table_args__ = (
        UniqueConstraint(
            "user_id",
            "grammar_article_id",
            name="uq_user_grammar_user_article",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    grammar_article_id: int = Field(foreign_key="grammar_article.id", index=True)
    is_favorite: bool = Field(default=False)
    total_read_seconds: int = Field(default=0)
    session_started_at: Optional[datetime] = None
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: datetime = Field(default_factory=datetime.utcnow)
