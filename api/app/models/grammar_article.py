"""Localized article text for a grammar catalog feature."""

from datetime import datetime
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import SQLModel, Field


class GrammarArticle(SQLModel, table=True):
    """Article content for one grammar catalog feature in one language."""
    __tablename__ = "grammar_article"
    __table_args__ = (
        UniqueConstraint(
            "grammar_catalog_id",
            "language_code",
            name="uq_grammar_article_catalog_language",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    grammar_catalog_id: int = Field(foreign_key="grammar_catalog.id")
    language_code: str = Field(foreign_key="languages.code", max_length=2)
    description: str
    title: str
    text: str
    created_at: datetime = Field(default_factory=datetime.utcnow)
