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
