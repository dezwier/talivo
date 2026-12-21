"""
Grammar breakdown model.
Stores per-lemma, per-explanation-language grammatical breakdowns (word groups + one-sentence explanations).
"""
from datetime import datetime
from typing import TYPE_CHECKING, Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.lemma import Lemma


class GrammarBreakdown(SQLModel, table=True):
    """One model's grammatical breakdown of a lemma in a given explanation language.

    Each model keeps its own version (ai_model_service picks which one a user sees)."""
    __tablename__ = "grammar_breakdown"
    __table_args__ = (
        UniqueConstraint(
            "lemma_id", "explanation_language_code", "model",
            name="uq_grammar_breakdown_lemma_lang_model",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    lemma_id: int = Field(foreign_key="lemma.id")
    explanation_language_code: str = Field(foreign_key="languages.code", max_length=2)

    # JSON array: word lemmas [{"feature": "...", "explanation": "..."}, ...];
    # phrase/sentence lemmas [{"word_group": "...", "explanation": "..."}, ...]
    explanation: str
    # Key of the source lemma version. Older rows did not record a separate writer.
    generated_by: Optional[str] = Field(default=None, max_length=64)
    prompt_version: str | None = Field(default=None)
    model: str = Field(default="gpt-5-mini", max_length=64)
    created_at: datetime = Field(default_factory=datetime.utcnow)

    # Relationship to lemma only; explanation_language_code is just the FK (no Relationship to Language
    # to avoid ORM metadata issues when multiple tables reference languages).
    lemma: "Lemma" = Relationship(back_populates="grammar_breakdowns")
