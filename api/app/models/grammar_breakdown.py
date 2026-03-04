"""
Grammar breakdown model.
Stores per-lemma, per-explanation-language grammatical breakdowns (word groups + one-sentence explanations).
"""
from sqlmodel import SQLModel, Field, Relationship
from typing import Optional, TYPE_CHECKING

if TYPE_CHECKING:
    from app.models.lemma import Lemma
    from app.models.language import Language


class GrammarBreakdown(SQLModel, table=True):
    """One grammatical breakdown for a lemma in a given explanation language."""
    __tablename__ = "grammar_breakdown"

    id: Optional[int] = Field(default=None, primary_key=True)
    lemma_id: int = Field(foreign_key="lemma.id")
    explanation_language_code: str = Field(foreign_key="languages.code", max_length=2)

    # JSON array: [{"word_group": "...", "explanation": "..."}, ...]
    explanation: str

    # Relationships
    lemma: "Lemma" = Relationship(back_populates="grammar_breakdowns")
    explanation_language: "Language" = Relationship()
