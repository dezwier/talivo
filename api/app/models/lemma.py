"""
Lemma model.
"""
from datetime import datetime
from typing import TYPE_CHECKING, List, Optional

from sqlalchemy import Column, Index
from sqlalchemy import String as SAString
from sqlmodel import Field, Relationship, SQLModel

# Import related models so SQLAlchemy can resolve relationship targets when configuring the mapper.
# Order avoids circular imports (concept/language do not import lemma at runtime).
from app.models.concept import Concept
from app.models.enums import LemmaEntryKind
from app.models.grammar_breakdown import GrammarBreakdown
from app.models.language import Language
from app.models.user_lemma_script import UserLemmaScript

if TYPE_CHECKING:
    from app.models.lemma_script import LemmaScript
    from app.models.lemma_word import LemmaWord


class Lemma(SQLModel, table=True):
    """Lemma table - language-specific representation of a concept."""
    __tablename__ = "lemma"
    __table_args__ = (
        Index("ix_lemma_concept_id_language_code", "concept_id", "language_code"),
        Index("ix_lemma_language_code", "language_code"),
        Index("ix_lemma_language_pack_place", "language_code", "pack_place"),
    )
    # Text content now lives in lemma_script rows (default script text is canonical).

    id: Optional[int] = Field(default=None, primary_key=True)
    concept_id: int = Field(foreign_key="concept.id")
    updated_by_user_id: Optional[int] = Field(default=None, foreign_key="user.id")
    language_code: str = Field(foreign_key="languages.code", max_length=2)
    entry_kind: LemmaEntryKind = Field(
        default=LemmaEntryKind.SENTENCE,
        sa_column=Column(SAString, nullable=False, server_default=LemmaEntryKind.SENTENCE.value),
    )
    ipa: Optional[str] = None  # Pronunciation in IPA symbols
    description: Optional[str] = None  # Description in the target language
    confidence_score: Optional[float] = None  # Confidence score for the lemma
    status: Optional[str] = None  # Status of the lemma
    source: Optional[str] = None  # Source of the lemma data
    notes: Optional[str] = None  # Additional notes for the lemma
    audio_mtime: Optional[int] = None  # Unix seconds; null = no lemma audio
    # The card's place in its CEFR level for this language, from 1 (concept_service/pack_view.py).
    # Null: the language follows the shared pack order, or the card has no place yet.
    pack_place: Optional[int] = None
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: Optional[datetime] = None

    # Relationships (use concrete classes so mapper can resolve names)
    concept: Concept = Relationship(back_populates="lemmas")
    language: Language = Relationship(back_populates="lemmas")
    user_lemma_scripts: List[UserLemmaScript] = Relationship(back_populates="lemma")
    grammar_breakdowns: List[GrammarBreakdown] = Relationship(back_populates="lemma")
    script_texts: List["LemmaScript"] = Relationship(back_populates="lemma")
    word_features: Optional["LemmaWord"] = Relationship(back_populates="lemma")

