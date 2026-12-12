"""Admin concept browsing and editing schemas."""

from typing import List, Optional

from pydantic import BaseModel, Field


class ConceptAdminTopicSummary(BaseModel):
    id: int
    name: str
    icon: Optional[str] = None

class ConceptAdminTopicListResponse(BaseModel):
    items: List[ConceptAdminTopicSummary]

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
