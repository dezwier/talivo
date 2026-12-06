"""
Script model.
"""
from typing import TYPE_CHECKING, List, Optional

from sqlalchemy import Column
from sqlalchemy import Float as SAFloat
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
    # Relative scale for lemma lines when the lemma language is the learning language.
    learning_font_size: float = Field(
        default=1.2,
        sa_column=Column(
            SAFloat(),
            nullable=False,
            server_default="1.2",
        ),
    )
    # When false, script text is generated/stored but hidden from cards, filters, and lessons.
    show_in_app: bool = Field(default=True)

    language_links: List["LanguageScript"] = Relationship(back_populates="script")
    lemma_links: List["LemmaScript"] = Relationship(back_populates="script")
    user_lemma_links: List["UserLemmaScript"] = Relationship(back_populates="script")
