"""
One theory card of a language pair's course: a catalog row and, once made, its card content.
"""
from datetime import datetime
from typing import Any, Optional

from sqlalchemy import JSON, Column, UniqueConstraint
from sqlmodel import Field, SQLModel


class TheoryCard(SQLModel, table=True):
    """A bit of theory in a pair's catalog generation; ``content`` stays None until the card is made."""

    __tablename__ = "theory_card"
    __table_args__ = (
        UniqueConstraint(
            "native_language_code",
            "learning_language_code",
            "generation",
            "name",
            name="uq_theory_card_pair_generation_name",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    native_language_code: str = Field(foreign_key="languages.code", max_length=2, index=True)
    learning_language_code: str = Field(foreign_key="languages.code", max_length=2, index=True)
    generation: int
    step: int
    name: str
    cefr: str = Field(max_length=4)
    scope: str
    example: str
    catalog_llm_model: str = Field(max_length=128)
    time_inserted: datetime = Field(default_factory=datetime.utcnow)

    # SQL NULL (not JSON 'null') without content; "has content" queries test card_llm_model.
    content: Optional[dict[str, Any]] = Field(default=None, sa_column=Column(JSON(none_as_null=True), nullable=True))
    card_llm_model: Optional[str] = Field(default=None, max_length=128)
    card_time_inserted: Optional[datetime] = None
    card_failed_at: Optional[datetime] = None  # the last failed try; cleared when the card is made

    image_path: Optional[str] = Field(default=None, max_length=255)
    image_mtime: Optional[int] = None
    image_model: Optional[str] = Field(default=None, max_length=64)
    image_failed_at: Optional[datetime] = None  # the last failed try; cleared when the image is made
