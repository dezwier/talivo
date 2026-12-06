"""
Concept model.
"""
from datetime import datetime
from typing import TYPE_CHECKING, List, Optional

from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.concept_topic import ConceptTopic
    from app.models.lemma import Lemma


class Concept(SQLModel, table=True):
    """Concept table - represents a concept that can have multiple language lemmas (phrases only, user-created)."""
    __tablename__ = "concept"

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: Optional[int] = Field(default=None, foreign_key="user.id")  # Creator; null after account deletion
    updated_by_user_id: Optional[int] = Field(default=None, foreign_key="user.id")
    term: str  # English translation for the concept (mandatory)
    description: Optional[str] = None
    cefr: Optional[str] = Field(default=None, max_length=4)
    example_sentence: Optional[str] = None
    word_type: Optional[str] = Field(default=None, max_length=32)
    attribution: Optional[str] = None  # e.g. photo credit; shown below image in PDF
    photo_created_at: Optional[datetime] = None  # When the photo was taken (from EXIF or manual)
    image_mtime: Optional[int] = None  # Unix seconds; null = no concept image
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: Optional[datetime] = None

    # Relationships
    concept_topics: List["ConceptTopic"] = Relationship(back_populates="concept")
    lemmas: List["Lemma"] = Relationship(back_populates="concept")
