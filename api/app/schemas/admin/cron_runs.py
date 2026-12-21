"""Admin prefill runs (the Cards and Course tabs' generate buttons) and the Cards tab's filters.
The Course tab's buttons send natives, languages (learning languages), cefr, user_languages and
model and prompt status. Only a prompt filter or stale_prompts refreshes current-model work."""

from datetime import datetime
from typing import Any, List, Literal, Optional

from pydantic import BaseModel, Field

# After the current names, the old ones (admin_cron_run_service OLD_JOB_TYPES), from an admin
# older than them; a run reports the current name.
AdminCronJobType = Literal[
    "vocab_image", "vocab_lemma", "vocab_breakdown", "theory_catalog", "theory_card",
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
    model: str = Field(
        "", description="Lemma and card levels and the Course: '' everything, a text model only its work, "
        "'missing' only what no model made",
    )
    prompt_status: Literal["", "current", "outdated", "untracked"] = ""
    stale_prompts: bool = Field(
        False, description="Also make again the current model's work whose instructions are not today's "
        "(outdated or untracked); a prompt_status overrides it",
    )
    image_model: str = Field("", description="Concept level: '' everything, an image model only its images, 'missing' only concepts without one")


class AdminCronRunStartRequest(BaseModel):
    generation_model: str | None = None
    job_type: AdminCronJobType
    max_items: int = Field(100, ge=1, le=10000)
    filters: CardsFilterBody = Field(default_factory=CardsFilterBody)


class AdminCronRunResponse(BaseModel):
    id: str
    # Any job type: a run of a job since removed (theory_images) still lists.
    generation_model: str | None = None
    job_type: str
    status: AdminCronRunStatus
    max_items: int
    candidate_count: int = Field(..., ge=0, description="Candidates under the filters when it started")
    total: int = Field(..., ge=0, description="Items this run makes: the first max_items candidates")
    done: int = 0
    failed: int = 0
    filters: dict[str, Any] = Field(default_factory=dict)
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
