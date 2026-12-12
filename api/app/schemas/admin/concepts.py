"""Admin concept browsing and editing schemas."""

from datetime import datetime
from typing import List, Literal, Optional

from pydantic import BaseModel, Field


class ConceptAdminTopicSummary(BaseModel):
    id: int
    name: str
    icon: Optional[str] = None

class ConceptAdminTopicListResponse(BaseModel):
    items: List[ConceptAdminTopicSummary]

class ConceptAdminLemmaSummary(BaseModel):
    """Lemma text for one language (default script), for admin tooltips."""

    language_code: str
    language_name: str
    text: Optional[str] = None
    entry_kind: Optional[str] = None

class ConceptAdminListItem(BaseModel):
    """One concept row for the Cards tab table (all concept columns + lemma_count)."""

    id: int
    user_id: Optional[int] = None
    updated_by_user_id: Optional[int] = None
    term: str
    description: Optional[str] = None
    cefr: Optional[str] = None
    example_sentence: Optional[str] = None
    word_type: Optional[str] = None
    attribution: Optional[str] = None
    photo_created_at: Optional[datetime] = None
    created_at: datetime
    updated_at: Optional[datetime] = None
    lemma_count: int = Field(..., ge=0)
    lemmas: List[ConceptAdminLemmaSummary] = Field(default_factory=list)
    image_url: Optional[str] = None
    topics: List[ConceptAdminTopicSummary] = Field(default_factory=list)

class ConceptAdminListResponse(BaseModel):
    items: List[ConceptAdminListItem]
    total: int

class ConceptAdminUpdateRequest(BaseModel):
    """Admin edit form for a concept (Cards tab)."""

    term: str = Field(..., min_length=1)
    description: Optional[str] = None
    example_sentence: Optional[str] = None
    cefr: Optional[str] = Field(None, max_length=4)
    word_type: Optional[str] = Field(None, max_length=32)
    attribution: Optional[str] = None
    topic_ids: Optional[List[int]] = None

class ConceptAdminUpdateResponse(BaseModel):
    id: int
    term: str
    description: Optional[str] = None
    example_sentence: Optional[str] = None
    cefr: Optional[str] = None
    word_type: Optional[str] = None
    attribution: Optional[str] = None
    topics: List[ConceptAdminTopicSummary] = Field(default_factory=list)
    lemmas_regenerated: bool = False
    languages_regenerated: int = Field(0, ge=0)

class ConceptAdminRegenerateImageResponse(BaseModel):
    id: int
    image_url: Optional[str] = None

class ConceptAdminDimensionsResponse(BaseModel):
    """Filter dimensions for the Cards tab concept table."""

    cefr_levels: List[str]
    word_types: List[str]
    entry_kinds: List[Literal["word", "phrase", "sentence"]] = Field(
        default_factory=lambda: ["word", "phrase", "sentence"]
    )
    # The admin's text models, newest first: the Cards table's lemma model filter.
    text_models: List[str] = Field(default_factory=list)
