"""
LemmaScript model.
"""
from typing import TYPE_CHECKING

from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.lemma import Lemma
    from app.models.script import Script


class LemmaScript(SQLModel, table=True):
    """Script-specific lemma text."""
    __tablename__ = "lemma_script"

    lemma_id: int = Field(foreign_key="lemma.id", primary_key=True)
    script_id: int = Field(foreign_key="script.id", primary_key=True)
    text: str

    lemma: "Lemma" = Relationship(back_populates="script_texts")
    script: "Script" = Relationship(back_populates="lemma_links")
