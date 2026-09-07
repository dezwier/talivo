"""Cron run control and log schemas."""

from datetime import datetime
from typing import List, Literal, Optional

from pydantic import BaseModel, ConfigDict, Field

AdminCronJobType = Literal[
    "image_prefill", "lemma_prefill", "grammar_breakdown_prefill"
]
AdminCronRunStatus = Literal[
    "pending", "running", "completed", "failed", "cancelled"
]


class AdminCronRunStartRequest(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    job_type: AdminCronJobType
    max_items: int = Field(100, ge=1, le=10000)
    from_: Optional[str] = Field(None, alias="from")
    to: Optional[str] = None
    entry_kind: Optional[List[Literal["word", "phrase", "sentence"]]] = None
    cefr: Optional[List[str]] = None
    word_type: Optional[List[str]] = None
    language: Optional[List[str]] = None
    user_id: Optional[int] = None
    term_contains: Optional[str] = None
    description_contains: Optional[str] = None
    topic_id: Optional[List[int]] = None
    has_image: Optional[List[int]] = None
    topic_visibility: Optional[List[Literal["public", "private"]]] = None
    prefill_languages: Optional[List[str]] = Field(
        None,
        description="Lemma/grammar target languages for this run (separate from table language filter)",
    )

class AdminCronRunResponse(BaseModel):
    id: str
    job_type: AdminCronJobType
    status: AdminCronRunStatus
    max_items: int
    matched_concept_count: int = Field(..., ge=0)
    admin_user_id: int
    exit_code: Optional[int] = None
    stats: Optional[dict] = None
    cancel_requested: bool = False
    started_at: datetime
    finished_at: Optional[datetime] = None

class AdminCronRunListResponse(BaseModel):
    items: List[AdminCronRunResponse]

class AdminCronRunLogsResponse(BaseModel):
    lines: List[str]
    cursor: int = Field(..., ge=0)
    status: AdminCronRunStatus
    done: bool
