"""Admin prefill runs (the Cards and Course tabs' generate buttons) and the Cards tab's filters.
The Course tab's buttons send natives, languages (learning languages) and cefr; a Course row's
Remake sends overwrite (theory_cards only)."""

from datetime import datetime
from typing import Any, List, Literal, Optional

from pydantic import BaseModel, Field

# grammar_breakdown_prefill: the lemma breakdown prefill's old name, from an admin older than it.
AdminCronJobType = Literal[
    "image_prefill", "lemma_prefill", "lemma_breakdown_prefill", "grammar_breakdown_prefill",
    "course_catalog", "theory_cards",
]
AdminCronRunStatus = Literal[
    "pending", "running", "completed", "failed", "cancelled"
]


class CardsFilterBody(BaseModel):
    """The Cards tab's sidebar filters; an empty list means any."""

    topic_ids: List[int] = Field(default_factory=list)
    cefr: List[str] = Field(default_factory=list)
    word_types: List[str] = Field(default_factory=list)
    term: str = ""
    languages: List[str] = Field(default_factory=list, description="Lemma languages")
    natives: List[str] = Field(default_factory=list, description="Card explanation languages")
    entry_kinds: List[Literal["word", "sentence"]] = Field(default_factory=list)
    user_languages: bool = Field(False, description="Only languages some user speaks or learns")
    model: str = Field("", description="Lemma and card levels: '' everything, a text model only its work, 'missing' only what no model made")
    image_model: str = Field("", description="Concept level: '' everything, an image model only its images, 'missing' only concepts without one")


class AdminCronRunStartRequest(BaseModel):
    job_type: AdminCronJobType
    max_items: int = Field(100, ge=1, le=10000)
    filters: CardsFilterBody = Field(default_factory=CardsFilterBody)
    overwrite: bool = Field(
        False, description="theory_cards only (a Course row's Remake): also remake the cards the current model made",
    )


class AdminCronRunResponse(BaseModel):
    id: str
    # Any job type: a run of a job since removed (theory_images) still lists.
    job_type: str
    status: AdminCronRunStatus
    max_items: int
    candidate_count: int = Field(..., ge=0, description="Candidates under the filters when it started")
    total: int = Field(..., ge=0, description="Items this run makes: the first max_items candidates")
    done: int = 0
    failed: int = 0
    filters: dict[str, Any] = Field(default_factory=dict)
    overwrite: bool = False
    admin_user_id: int
    exit_code: Optional[int] = None
    error: Optional[str] = None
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
