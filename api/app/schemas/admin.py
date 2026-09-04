"""Admin API request/response schemas."""
from datetime import datetime
from typing import Dict, List, Literal, Optional

from pydantic import BaseModel, EmailStr, Field, ConfigDict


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
    """One bucket for exercise counts (learner-local clock)."""

    slot: int = Field(
        ...,
        ge=0,
        description=(
            "Bucket index: hour 0–23 / half-hour 0–47; weekday 0–6 (Mon–Sun); "
            "day of month 0–30 (day 1–31); day of year 0–365 (DOY 1–366)"
        ),
    )
    success_count: int = Field(..., ge=0)
    hint_count: int = Field(..., ge=0)
    fail_count: int = Field(..., ge=0)


class ExercisesByHourResponse(BaseModel):
    """Stacked bar data: exercises grouped in each learner's local timezone."""

    breakdown: Literal["time_of_day", "weekday", "day_of_month", "day_of_year"] = Field(
        ...,
        description="How end_time is bucketed in local wall time",
    )
    granularity: Optional[Literal["hour", "half_hour"]] = Field(
        None,
        description="Only set when breakdown is time_of_day",
    )
    slot_count: int = Field(..., description="Number of buckets (dense series)")
    buckets: List[ExercisesByHourBucket]


class ExerciseDimensionsLanguageRow(BaseModel):
    language_code: str
    language_name: str


class ExerciseDimensionsResponse(BaseModel):
    """Distinct exercise types and languages (for Learn tab filters)."""

    exercise_types: List[str]
    languages: List[ExerciseDimensionsLanguageRow]


class UserDimensionsResponse(BaseModel):
    """Distinct native and learning languages on user profiles (User tab filters)."""

    native_languages: List[ExerciseDimensionsLanguageRow]
    learning_languages: List[ExerciseDimensionsLanguageRow]


class LanguageCatalogRow(BaseModel):
    """Teaching language in the catalog (admin config checklist)."""

    code: str
    name: str


class LanguageCatalogResponse(BaseModel):
    """All teaching languages for admin configuration."""

    languages: List[LanguageCatalogRow]


class UsersOverTimeResponse(BaseModel):
    """Daily new user counts (by created_at)."""

    buckets: List[DailyCountBucket]


class UserAdminListItem(BaseModel):
    """Single user row for the admin User tab table."""

    id: int
    username: str
    email: str
    full_name: Optional[str] = None
    lang_native: str
    lang_learning: str
    created_at: datetime
    is_admin: bool = False
    is_subscriber: bool = False
    timezone: Optional[str] = None
    trophy_write_count: int = 0
    trophy_learn_count: int = 0
    trophy_graduate_count: int = 0
    daily_goal: int = 10


class UserAdminListResponse(BaseModel):
    items: List[UserAdminListItem]
    total: int = Field(..., ge=0)


class UserAdminUpdateRequest(BaseModel):
    """Partial update for a user row in the admin User tab."""

    username: Optional[str] = Field(None, min_length=3, max_length=50)
    email: Optional[EmailStr] = None
    full_name: Optional[str] = Field(None, max_length=200)
    lang_native: Optional[str] = Field(None, max_length=8)
    lang_learning: Optional[str] = Field(None, max_length=8)
    is_admin: Optional[bool] = None
    is_subscriber: Optional[bool] = None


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


class GrammarLemmaDimensionsLanguageRow(BaseModel):
    """Native–learning pair present in grammar_catalog (for admin Grammar chart filters).

    ``language_code`` is the pair stem (``en-it``); ``language_name`` is a display label.
    """

    language_code: str
    language_name: str
    tagged_lemma_count: int = Field(
        ...,
        ge=0,
        description="Distinct lemmas with ≥1 grammar tag in this pair (non-empty term)",
    )


class GrammarLemmaDimensionsResponse(BaseModel):
    """Filter dimensions for grammar feature / lemma counts."""

    languages: List[GrammarLemmaDimensionsLanguageRow]
    cefr_levels: List[str]
    categories: List[str] = Field(
        ...,
        description="First segment of grammar_catalog.name before '.', sorted (matches mobile app)",
    )


class GrammarFeatureLemmaCountRow(BaseModel):
    grammar_catalog_id: int
    feature_name: str
    lemma_count: int = Field(..., ge=0)
    cefr: str = Field(..., description="grammar_catalog.cefr")
    step: Optional[int] = Field(None, description="YAML order within the native–learning pair; nulls sort last in admin UI")
    category_key: str = Field(
        ...,
        description="First segment of feature_name before '.' (matches mobile grammar category)",
    )


class GrammarFeatureLemmaCountsResponse(BaseModel):
    rows: List[GrammarFeatureLemmaCountRow]


class GrammarFeatureReadTotalRow(BaseModel):
    grammar_catalog_id: int
    total_read_seconds: int = Field(
        ...,
        ge=0,
        description="Sum of user_grammar.total_read_seconds for this feature (all users, all article locales)",
    )
    reader_count: int = Field(
        ...,
        ge=0,
        description="Distinct users with total_read_seconds > 0 for any article under this catalog",
    )
    favorite_count: int = Field(
        ...,
        ge=0,
        description="Count of user_grammar rows with is_favorite true (per user×article locale) under this catalog",
    )


class GrammarFeatureReadTotalsResponse(BaseModel):
    rows: List[GrammarFeatureReadTotalRow]


class GrammarPairOverviewLanguageRow(BaseModel):
    language_code: str
    language_name: str


class GrammarPairOverviewRow(BaseModel):
    pair_key: str
    native_language_code: str
    native_language_name: str
    learning_language_code: str
    learning_language_name: str
    cefr: str = Field(..., description="CEFR band for this pair+level row")
    user_count: int = Field(
        ...,
        ge=0,
        description=(
            "Learners at this CEFR or any later catalog band on the pair "
            "(an A2 learner also counts for A1)"
        ),
    )
    read_count: int = Field(
        ...,
        ge=0,
        description="Finished article lessons for this pair+CEFR (user×article with is_read)",
    )
    lesson_count: int = Field(..., ge=0)
    article_count: int = Field(..., ge=0)
    quiz_article_count: int = Field(..., ge=0)
    quiz_question_count: int = Field(..., ge=0)


class GrammarPairOverviewResponse(BaseModel):
    """Guides tab coverage: one row per native–learning pair and CEFR band."""

    rows: List[GrammarPairOverviewRow]
    cefr_levels: List[str]
    native_languages: List[GrammarPairOverviewLanguageRow]
    learning_languages: List[GrammarPairOverviewLanguageRow]
    models: List[str] = []


class ContentReportAdminItem(BaseModel):
    """One content report row for the report queue."""

    report_target_type: str = "card"
    reported_user_id: Optional[int] = None
    id: int
    concept_id: Optional[int] = None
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


class ContentReportDimensionsResponse(BaseModel):
    """Distinct reason codes for report filters (DB + allowed submission codes)."""

    reason_codes: List[str]
    report_target_types: List[str]


class ContentReportPatchRequest(BaseModel):
    status: Optional[str] = None
    priority: Optional[int] = None


class ContentReportPatchResponse(BaseModel):
    id: int
    status: str
    priority: Optional[int] = None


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


class AdminOpsQueueCounts(BaseModel):
    user_waiting: Optional[int] = None
    admin_cron_waiting: Optional[int] = None


class AdminOpsPoolSnapshot(BaseModel):
    size: Optional[int] = None
    checkedout: Optional[int] = None
    overflow: Optional[int] = None
    checkedin: Optional[int] = None
    process_limit: Optional[int] = None


class AdminOpsPostgresSnapshot(BaseModel):
    max_connections: Optional[int] = None
    topology_budget: int = 90
    process_limit: Optional[int] = None


class AdminOpsTraffic(BaseModel):
    json_n: int = 0
    assets_n: int = 0


class AdminOpsHotPathStats(BaseModel):
    n: int = 0
    p50_ms: Optional[int] = None
    p95_ms: Optional[int] = None
    max_ms: Optional[int] = None


class AdminOpsHint(BaseModel):
    code: str
    severity: Literal["info", "warning", "error"]
    message: str


class AdminOpsResponse(BaseModel):
    captured_at: datetime
    queue_mode: Literal["redis", "in_process"]
    queues: AdminOpsQueueCounts
    pool: AdminOpsPoolSnapshot
    postgres: AdminOpsPostgresSnapshot
    lemma_indexes: Dict[str, bool]
    traffic: AdminOpsTraffic
    hot_paths: Dict[str, AdminOpsHotPathStats]
    hints: List[AdminOpsHint]


class AdminOpsCronRun(BaseModel):
    id: str
    started_at: datetime
    finished_at: Optional[datetime] = None
    exit_code: Optional[int] = None
    duration_s: Optional[float] = None
    summary: Optional[str] = None


class AdminOpsCronHistoryJob(BaseModel):
    id: str
    enabled: bool
    schedule: str
    status: Literal["ok", "partial", "running", "failed", "never"]
    last_started_at: Optional[datetime] = None
    last_finished_at: Optional[datetime] = None
    last_exit_code: Optional[int] = None
    last_duration_s: Optional[float] = None
    ok_n: int = 0
    partial_n: int = 0
    fail_n: int = 0
    runs: List[AdminOpsCronRun] = Field(default_factory=list)


class AdminOpsCronHistoryResponse(BaseModel):
    captured_at: datetime
    since: datetime
    jobs: List[AdminOpsCronHistoryJob]
