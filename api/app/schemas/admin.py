"""Admin API request/response schemas."""
from datetime import datetime
from typing import List, Optional

from pydantic import BaseModel, Field


class DailyCountBucket(BaseModel):
    """Single day bucket for time-series analytics."""

    date: str = Field(..., description="Calendar date YYYY-MM-DD (UTC bucket)")
    count: int = Field(..., ge=0)


class ConceptsOverTimeResponse(BaseModel):
    """Daily concept creation counts."""

    buckets: List[DailyCountBucket]


class ExercisesOverTimeResponse(BaseModel):
    """Daily exercise completion counts (by end_time)."""

    buckets: List[DailyCountBucket]


class LanguageCountRow(BaseModel):
    """Lemma count for one language code."""

    language_code: str
    language_name: str = Field(..., description="Display name from languages.name")
    count: int = Field(..., ge=0)


class LemmasByLanguageResponse(BaseModel):
    """Lemma counts grouped by language."""

    rows: List[LanguageCountRow]


class ContentReportAdminItem(BaseModel):
    """One content report row for the moderation queue."""

    id: int
    concept_id: int
    concept_term: str
    lemma_source_id: Optional[int] = None
    lemma_target_id: Optional[int] = None
    reason_code: str
    reason_text: Optional[str] = None
    status: str
    priority: Optional[int] = None
    created_at: datetime
    image_url: Optional[str] = None
    reported_by_user_id: int
    owned_by_user_id: int


class ContentReportListResponse(BaseModel):
    items: List[ContentReportAdminItem]
    total: int


class ContentReportStatusCount(BaseModel):
    status: str
    count: int = Field(..., ge=0)


class ContentReportStatsResponse(BaseModel):
    by_status: List[ContentReportStatusCount]


class ContentReportPatchRequest(BaseModel):
    status: Optional[str] = None
    priority: Optional[int] = None


class ContentReportPatchResponse(BaseModel):
    id: int
    status: str
    priority: Optional[int] = None
