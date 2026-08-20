"""
Per-session grammar article foreground reading duration events.
"""
from datetime import datetime
from typing import Optional

from sqlmodel import Field, SQLModel


class UserGrammarReadEvent(SQLModel, table=True):
    __tablename__ = "user_grammar_read_event"

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    grammar_article_id: int = Field(foreign_key="grammar_article.id", index=True)
    # grammar_catalog.learning_language_code (target language), not grammar_article.language_code.
    learning_language: str = Field(foreign_key="languages.code", max_length=2, index=True)
    started_at: datetime
    ended_at: datetime = Field(index=True)
    duration_seconds: int
    created_at: datetime = Field(default_factory=datetime.utcnow)
