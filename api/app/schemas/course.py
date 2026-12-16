"""
Theory card schemas.
"""
from typing import Optional

from pydantic import BaseModel, Field


class TheoryExample(BaseModel):
    """An example sentence with its translation."""
    text: str
    translation: str


class TheoryTable(BaseModel):
    """A small table: a header and its body rows."""
    header: list[str]
    rows: list[list[str]]


class TheoryCardContent(BaseModel):
    """The content of a theory card: a table or examples, never both."""
    title: str
    rule: str
    table: Optional[TheoryTable] = None
    examples: list[TheoryExample] = Field(default_factory=list)
    audio: bool = False
    words: list[str] = Field(default_factory=list)
    visual: str


class CourseCoverageRow(BaseModel):
    """One pair's CEFR level in its latest catalog generation: its cards by state and image."""
    stem: str
    native: str
    learning: str
    cefr: str
    generation: int
    catalog_llm_model: str
    total: int
    current: int
    older: int
    missing: int
    images: int
    users: int


class CourseOverviewResponse(BaseModel):
    rows: list[CourseCoverageRow]
    text_model: str
