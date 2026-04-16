"""
LanguageScript model.
"""
from typing import TYPE_CHECKING

from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.language import Language
    from app.models.script import Script


class LanguageScript(SQLModel, table=True):
    """Mapping between a language and its supported scripts."""
    __tablename__ = "language_script"

    language_code: str = Field(foreign_key="languages.code", primary_key=True, max_length=2)
    script_id: int = Field(foreign_key="script.id", primary_key=True)
    is_default: bool = Field(default=False)
    is_pronunciation: bool = Field(default=False)
    learning_order: int = Field(default=1, ge=1)

    language: "Language" = Relationship(back_populates="script_links")
    script: "Script" = Relationship(back_populates="language_links")
