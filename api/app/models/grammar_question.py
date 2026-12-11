"""
One quiz item for a grammar catalog article.
"""
from datetime import datetime
from typing import Any, Optional

from sqlalchemy import JSON, Column, UniqueConstraint
from sqlmodel import Field, SQLModel

from app.models.grammar_catalog import DEFAULT_GRAMMAR_GENERATION_MODEL

# What wrote the questions stored before quizzes were kept per text model.
LEGACY_QUESTION_MODEL = "gpt-5-mini"


class GrammarQuestion(SQLModel, table=True):
    """One question in an article's quiz bank (type-specific fields in payload).

    A catalog row keeps one question set per AI text model: ``llm_model`` names the article
    version (grammar_article.model) the set belongs to, i.e. the text model that wrote it.
    """

    __tablename__ = "grammar_question"
    __table_args__ = (
        UniqueConstraint(
            "grammar_catalog_id",
            "llm_model",
            "slug",
            name="uq_grammar_question_catalog_model_slug",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    grammar_catalog_id: int = Field(foreign_key="grammar_catalog.id", index=True)
    slug: str = Field(max_length=128)
    # The catalog's generation label (grammar_catalog.model), not the LLM.
    model: str = Field(default=DEFAULT_GRAMMAR_GENERATION_MODEL, max_length=128)
    llm_model: str = Field(default=LEGACY_QUESTION_MODEL, max_length=128)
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
