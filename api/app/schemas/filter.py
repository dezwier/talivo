"""
Filter configuration schema for concept filtering across endpoints.
"""
from pydantic import BaseModel, Field
from typing import Optional, List, Dict


class FilterConfig(BaseModel):
    """Filter configuration for concept queries.

    This config groups all filter parameters used across dictionary,
    lesson generation, and statistics endpoints.
    """
    user_id: Optional[int] = None
    visible_languages: Optional[str] = None  # Comma-separated list of visible language codes
    topic_ids: Optional[str] = None  # Comma-separated list of topic IDs to filter by
    include_without_topic: bool = True  # Include concepts without a topic (topic_id is null)
    has_images: Optional[int] = None  # 1 = include only concepts with images, 0 = include only concepts without images, null = include all
    has_audio: Optional[int] = None  # 1 = include only concepts with audio, 0 = include only concepts without audio, null = include all
    is_complete: Optional[int] = None  # 1 = include only complete concepts, 0 = include only incomplete concepts, null = include all
    search: Optional[str] = None  # Optional search query for concept.term and default lemma_script.text
    leitner_bins: Optional[str] = None  # Comma-separated list of bin numbers (e.g., "0,1,2,3"), or null if all bins selected
    learning_status: Optional[str] = None  # Comma-separated list (e.g., "new,due,learned"), or null if all statuses selected
    learning_script_codes: Optional[List[str]] = None  # Optional script-code list for lesson/script-level filters
    only_own_concepts: Optional[bool] = None  # When True, restrict to Concept.user_id == user_id (for generation: only cards you own)

    class Config:
        """Pydantic config."""
        json_schema_extra = {
            "example": {
                "user_id": 1,
                "visible_languages": "en,es",
                "topic_ids": "1,2,3",
                "include_without_topic": True,
                "has_images": 1,
                "has_audio": 0,
                "is_complete": 1,
                "search": "hello",
                "leitner_bins": "0,1,2",
                "learning_status": "new,due"
            }
        }


class DictionaryFilterRequest(BaseModel):
    """Request model for dictionary endpoint."""
    filter_config: FilterConfig
    page: int = 1
    page_size: int = 20
    # Options: "alphabetical", "alphabetical_desc", "recent", "recent_asc", "topic", "topic_desc", "random"
    sort_by: str = "alphabetical"
    # When sort_by is alphabetical or topic: which visible lemma language to sort by (card "front", e.g. learning language).
    alphabetical_sort_language: Optional[str] = None


class LemmaCountByLanguage(BaseModel):
    """Count of lemmas to generate for one language."""
    language_code: str = Field(..., description="Language code (e.g. en, fr)")
    count: int = Field(..., description="Number of lemmas to generate for this language")


class GeneratePreviewCountsResponse(BaseModel):
    """Response for dictionary generate-preview: counts only, no item list."""
    total_affected_cards: int = Field(..., description="Number of concepts (cards) that have at least one missing/incomplete lemma in visible languages")
    lemmas_per_language: List[LemmaCountByLanguage] = Field(..., description="Per-language counts")


class TopicCountsItem(BaseModel):
    """One topic to get concept count for (with user context for visibility)."""
    topic_id: int = Field(..., description="Topic ID")
    user_id: Optional[int] = Field(None, description="User ID for filter (e.g. topic creator); when set, counts concepts visible to that user in this topic")


class TopicCountsRequest(BaseModel):
    """Request for batch topic concept counts."""
    items: List[TopicCountsItem] = Field(..., description="List of topic_id + optional user_id to get count for")
    visible_language_codes: List[str] = Field(..., description="Language codes for visible lemmas (concepts must have at least one lemma in these)")


class TopicCountsResponse(BaseModel):
    """Response: topic_id (as string) -> concept count."""
    counts: Dict[str, int] = Field(..., description="Maps topic_id string to concept count")


class LessonGenerateRequest(BaseModel):
    """Request model for lesson generation endpoint."""
    filter_config: FilterConfig
    language: str  # Learning language
    native_language: Optional[str] = None  # Native language (optional, will use user's if not provided)
    max_n: Optional[int] = None  # Randomly select n concepts (learned: cards to learn; new: default 4; auto: learned batch size)
    include_with_user_lemma: bool = False  # Ignored when card_mode is set
    include_without_user_lemma: bool = True  # Ignored when card_mode is set
    # When set, overrides include_* and drives behavior: "auto" = try due first, else new (single round-trip)
    card_mode: Optional[str] = None  # "auto" | "new" | "learned"
    concept_id: Optional[int] = None  # Optional fixed concept ID for single-card lesson
    learning_script_codes: Optional[List[str]] = None  # Optional script codes to include for learning language


class StatsSummaryRequest(BaseModel):
    """Request model for stats summary endpoint."""
    filter_config: FilterConfig


class StatsLeitnerRequest(BaseModel):
    """Request model for Leitner distribution stats endpoint."""
    filter_config: FilterConfig
    language_code: str  # Learning language code


class StatsExercisesDailyRequest(BaseModel):
    """Request model for exercises daily stats endpoint (calendar: time per language per day)."""
    filter_config: FilterConfig
    metric_type: str = "time"  # Calendar uses time (minutes per language per day)
    days_back: int | None = 365  # Limit to last N days (reduces payload and query time; None = no limit)

