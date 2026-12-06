"""
Grammar breakdown model.
Stores per-lemma, per-explanation-language grammatical breakdowns (word groups + one-sentence explanations).
"""
from typing import TYPE_CHECKING, Optional

from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.lemma import Lemma


class GrammarBreakdown(SQLModel, table=True):
    """One grammatical breakdown for a lemma in a given explanation language."""
    __tablename__ = "grammar_breakdown"

    id: Optional[int] = Field(default=None, primary_key=True)
    lemma_id: int = Field(foreign_key="lemma.id")
    explanation_language_code: str = Field(foreign_key="languages.code", max_length=2)

    # JSON array: word lemmas [{"feature": "...", "explanation": "..."}, ...];
    # phrase/sentence lemmas [{"word_group": "...", "explanation": "..."}, ...]
    explanation: str

    # Relationship to lemma only; explanation_language_code is just the FK (no Relationship to Language
    # to avoid ORM metadata issues when multiple tables reference languages).
    lemma: "Lemma" = Relationship(back_populates="grammar_breakdowns")
