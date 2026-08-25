"""
One quiz item for a grammar catalog article.
"""
from datetime import datetime
from typing import Any, Optional

from sqlalchemy import Column, JSON, UniqueConstraint
from sqlmodel import Field, SQLModel

from app.models.grammar_catalog import DEFAULT_GRAMMAR_GENERATION_MODEL


class GrammarQuestion(SQLModel, table=True):
    """One question in an article's quiz bank (type-specific fields in payload)."""

    __tablename__ = "grammar_question"
    __table_args__ = (
        UniqueConstraint(
            "grammar_catalog_id",
            "slug",
            name="uq_grammar_question_catalog_slug",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    grammar_catalog_id: int = Field(foreign_key="grammar_catalog.id", index=True)
    slug: str = Field(max_length=128)
    model: str = Field(default=DEFAULT_GRAMMAR_GENERATION_MODEL, max_length=128)
    time_inserted: datetime = Field(default_factory=datetime.utcnow)
    sort_order: int = Field(default=0)
    chapter: int = Field(default=0)
    type: str = Field(max_length=16)
    # Pedagogical intent: "theory" (recall the rule) or "practice" (apply it).
    # Null until grammar_article_quiz (new banks) or the kind backfill has run.
    kind: Optional[str] = Field(default=None, max_length=16)
    prompt: str
    explain: str = Field(default="")
    payload: dict[str, Any] = Field(
        default_factory=dict,
        sa_column=Column(JSON, nullable=False),
    )
