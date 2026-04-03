"""Admin API request/response schemas."""
from datetime import datetime
from typing import List, Literal, Optional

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


class ExercisesByHourBucket(BaseModel):
    """One time-of-day slot for exercise counts (learner-local clock)."""

    slot: int = Field(..., ge=0, description="Hour 0–23 or half-hour index 0–47")
    success_count: int = Field(..., ge=0)
    hint_count: int = Field(..., ge=0)
    fail_count: int = Field(..., ge=0)


class ExercisesByHourResponse(BaseModel):
    """Stacked bar data: exercises by local hour or half-hour per user timezone."""

    granularity: Literal["hour", "half_hour"]
    slot_count: int = Field(..., description="24 for hour, 48 for half-hour")
    buckets: List[ExercisesByHourBucket]


class ExerciseDimensionsLanguageRow(BaseModel):
    language_code: str
    language_name: str


class ExerciseDimensionsResponse(BaseModel):
    """Distinct exercise types and languages (for Learn tab filters)."""

    exercise_types: List[str]
    languages: List[ExerciseDimensionsLanguageRow]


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
