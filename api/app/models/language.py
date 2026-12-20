"""
Language model.
"""
from typing import TYPE_CHECKING, List, Optional

from sqlalchemy import BigInteger, Column
from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.language_script import LanguageScript
    from app.models.lemma import Lemma


class Language(SQLModel, table=True):
    """Language table - stores supported languages."""
    __tablename__ = "languages"

    code: str = Field(primary_key=True, max_length=2)  # e.g., 'en', 'fr', 'es', 'jp'
    name: str  # English (British), French, Spanish, etc.
    has_gender: bool = Field(default=False)
    has_multiple_articles: bool = Field(default=False)
    category: str = Field(default="living", max_length=16)
    # Rough count of first- and second-language speakers (0: ancient or invented); ranks languages.
    speakers: Optional[int] = Field(default=None, sa_column=Column(BigInteger, nullable=True))
    # Regional variants of one language share a group (en and us: "english"); two languages of
    # one group never pair as native and learning language (app/services/language_variants.py).
    variant_group: Optional[str] = Field(default=None, max_length=16)

    # Relationships
    lemmas: List["Lemma"] = Relationship(back_populates="language")
    script_links: List["LanguageScript"] = Relationship(back_populates="language")

