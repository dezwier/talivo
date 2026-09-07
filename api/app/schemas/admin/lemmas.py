"""Lemma distribution schemas."""

from typing import List

from pydantic import BaseModel, Field


class LanguageCountRow(BaseModel):
    """Lemma count for one language code."""

    language_code: str
    language_name: str = Field(..., description="Display name from languages.name")
    count: int = Field(..., ge=0)

class LemmasByLanguageResponse(BaseModel):
    """Lemma counts grouped by language."""

    rows: List[LanguageCountRow]

class EntryKindCountRow(BaseModel):
    """Distribution bucket: lemma entry_kind, or concept word_type (null/blank → sentence)."""

    entry_kind: str
    count: int = Field(..., ge=0)

class EntryKindDistributionResponse(BaseModel):
    """Counts grouped by entry kind (lemma scope) or word type (card scope)."""

    rows: List[EntryKindCountRow]
