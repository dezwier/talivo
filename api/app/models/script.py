"""
Script model.
"""
from typing import List, Optional, TYPE_CHECKING

from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.language_script import LanguageScript
    from app.models.lemma_script import LemmaScript
    from app.models.user_lemma_script import UserLemmaScript


class Script(SQLModel, table=True):
    """Script table - stores supported writing systems."""
    __tablename__ = "script"

    id: Optional[int] = Field(default=None, primary_key=True)
    code: str = Field(index=True, unique=True)
    name: str
    type: str

    language_links: List["LanguageScript"] = Relationship(back_populates="script")
    lemma_links: List["LemmaScript"] = Relationship(back_populates="script")
    user_lemma_links: List["UserLemmaScript"] = Relationship(back_populates="script")
