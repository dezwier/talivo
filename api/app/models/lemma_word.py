"""
LemmaWord model.
"""
from typing import TYPE_CHECKING, Optional

from sqlalchemy import JSON, Column
from sqlalchemy import Enum as SAEnum
from sqlmodel import Field, Relationship, SQLModel

from app.models.enums import LemmaGender

if TYPE_CHECKING:
    from app.models.lemma import Lemma


class LemmaWord(SQLModel, table=True):
    """Word-only metadata for a lemma."""
    __tablename__ = "lemma_word"

    lemma_id: int = Field(foreign_key="lemma.id", primary_key=True)
    pos: Optional[str] = None
    gender: Optional[LemmaGender] = Field(
        default=None,
        sa_column=Column(
            SAEnum(
                LemmaGender,
                name="lemma_gender",
                values_callable=lambda enum_cls: [item.value for item in enum_cls],
            ),
            nullable=True,
        ),
    )
    article: Optional[str] = None
    example_sentence: Optional[str] = None
    # A second form this meaning needs (see LemmaWordVariantKind); the headword keeps the first.
    variant_kind: Optional[str] = Field(default=None, max_length=16)
    variant_text: Optional[str] = None
    details: Optional[dict[str, str]] = Field(default=None, sa_column=Column(JSON(none_as_null=True)))

    lemma: "Lemma" = Relationship(back_populates="word_features")
