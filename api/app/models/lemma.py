"""
Lemma model.
"""
from sqlmodel import SQLModel, Field, Relationship
from typing import Optional, List, TYPE_CHECKING
from datetime import datetime

# Import related models so SQLAlchemy can resolve relationship targets when configuring the mapper.
# Order avoids circular imports (concept/language do not import lemma at runtime).
from app.models.concept import Concept
from app.models.language import Language
from app.models.user_lemma import UserLemma
from app.models.user_lemma_script import UserLemmaScript
from app.models.grammar_breakdown import GrammarBreakdown

if TYPE_CHECKING:
    from app.models.lemma_script import LemmaScript


class Lemma(SQLModel, table=True):
    """Lemma table - language-specific representation of a concept."""
    __tablename__ = "lemma"
    # Note: Unique constraint is enforced via case-insensitive functional index
    # uq_lemma_concept_language_term_ci on (concept_id, language_code, LOWER(TRIM(term)))
    # This prevents duplicates like "Abandon" and "abandon"

    id: Optional[int] = Field(default=None, primary_key=True)
    concept_id: int = Field(foreign_key="concept.id")
    updated_by_user_id: Optional[int] = Field(default=None, foreign_key="user.id")
    language_code: str = Field(foreign_key="languages.code", max_length=2)
    term: str  # The phrase/translation in the target language
    ipa: Optional[str] = None  # Pronunciation in IPA symbols
    description: Optional[str] = None  # Description in the target language
    confidence_score: Optional[float] = None  # Confidence score for the lemma
    status: Optional[str] = None  # Status of the lemma
    source: Optional[str] = None  # Source of the lemma data
    notes: Optional[str] = None  # Additional notes for the lemma
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: Optional[datetime] = None

    # Relationships (use concrete classes so mapper can resolve names)
    concept: Concept = Relationship(back_populates="lemmas")
    language: Language = Relationship(back_populates="lemmas")
    user_lemmas: List[UserLemma] = Relationship(back_populates="lemma")
    user_lemma_scripts: List[UserLemmaScript] = Relationship(back_populates="lemma")
    grammar_breakdowns: List[GrammarBreakdown] = Relationship(back_populates="lemma")
    script_texts: List["LemmaScript"] = Relationship(back_populates="lemma")

