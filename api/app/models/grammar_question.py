"""
One quiz item for a grammar catalog article.
"""
from typing import Any, Optional

from sqlalchemy import Column, JSON, UniqueConstraint
from sqlmodel import Field, SQLModel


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
    sort_order: int = Field(default=0)
    chapter: int = Field(default=0)
    type: str = Field(max_length=16)
    prompt: str
    explain: str = Field(default="")
    payload: dict[str, Any] = Field(
        default_factory=dict,
        sa_column=Column(JSON, nullable=False),
    )
