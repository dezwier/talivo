"""
Language model.
"""
from sqlmodel import SQLModel, Field, Relationship
from typing import List, TYPE_CHECKING

if TYPE_CHECKING:
    from app.models.lemma import Lemma
    from app.models.language_script import LanguageScript


class Language(SQLModel, table=True):
    """Language table - stores supported languages."""
    __tablename__ = "languages"
    
    code: str = Field(primary_key=True, max_length=2)  # e.g., 'en', 'fr', 'es', 'jp'
    name: str  # English (British), French, Spanish, etc.
    has_gender: bool = Field(default=False)
    has_multiple_articles: bool = Field(default=False)
    category: str = Field(default="living", max_length=16)
    
    # Relationships
    lemmas: List["Lemma"] = Relationship(back_populates="language")
    script_links: List["LanguageScript"] = Relationship(back_populates="language")

