"""
Filter configuration schema for concept filtering across endpoints.
"""
from typing import Dict, List, Optional

from pydantic import BaseModel, Field


class FilterConfig(BaseModel):
    """Filter configuration for concept queries.

    This config groups all filter parameters used across dictionary,
    lesson generation, and statistics endpoints.
    """
    user_id: Optional[int] = None
    visible_languages: Optional[str] = None  # Comma-separated list of visible language codes
    topic_ids: Optional[str] = None  # Comma-separated list of topic IDs to filter by
    # Visible filter-sheet deck ids. When set with a selected topic_ids subset,
    # cards whose topics are all outside this list stay included (orphaned /
    # unfollowed catalogs). Omit for legacy include-only topic matching.
    available_topic_ids: Optional[str] = None
    include_without_topic: bool = True  # Include concepts without a topic (topic_id is null)
    has_images: Optional[int] = None  # 1 = include only concepts with images, 0 = include only concepts without images, null = include all
    has_audio: Optional[int] = None  # 1 = include only concepts with audio, 0 = include only concepts without audio, null = include all
    is_complete: Optional[int] = None  # 1 = include only complete concepts, 0 = include only incomplete concepts, null = include all
    search: Optional[str] = None  # Optional search query for concept.term and default lemma_script.text
    leitner_bins: Optional[str] = None  # Comma-separated list of bin numbers (e.g., "0,1,2,3"), or null if all bins selected
    learning_status: Optional[str] = None  # Comma-separated list (e.g., "new,due,learned"), or null if all statuses selected
    card_kinds: Optional[str] = None  # Comma-separated list (e.g., "words,sentences"), or null if all kinds selected
    word_types: Optional[str] = None  # Comma-separated POS list (e.g., "noun,verb"), or null if all selected
    learning_script_codes: Optional[List[str]] = None  # Optional script-code list for lesson/script-level filters
    only_own_concepts: Optional[bool] = None  # When True, restrict to Concept.user_id == user_id (for generation: only cards you own)
    # The language whose pack order decides which cards a vocab pack holds (pack_view.py). Set by
    # the server from the viewer; unset, the shared order.
    learning_language: Optional[str] = None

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
                "learning_status": "new,due",
                "card_kinds": "words,sentences",
                "word_types": "noun,verb",
            }
        }


class DictionaryFilterRequest(BaseModel):
    """Request model for dictionary endpoint."""
    filter_config: FilterConfig
    page: int = 1
    page_size: int = 20
    # Options: "alphabetical", "recent", "recent_asc", "random"
    sort_by: str = "alphabetical"
    # When sort_by is random: the shuffle, kept for every page of one list (a new one reshuffles).
    # Without it, the shuffle is the user's of the day.
    random_seed: Optional[int] = None
    # When sort_by is alphabetical: which visible lemma language to sort by (card "front", e.g. learning language).
    alphabetical_sort_language: Optional[str] = None
    # When True, also compute filter-sheet facet counts (currently without-topic).
    include_facet_counts: bool = False
    # When True, `total` is a real COUNT of matching concepts (filter-sheet preview).
    include_total_count: bool = False


class DictionaryFacetCountsRequest(BaseModel):
    """Cheap filter-sheet counts without loading dictionary cards."""
    filter_config: FilterConfig


class DictionaryFacetCountsResponse(BaseModel):
    """Facet counts for the dictionary/learn filter sheet."""
    total_concepts_without_topic: Optional[int] = None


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
    max_n: Optional[int] = None  # Randomly select n concepts (learned/practice: batch size; new: default 4)
    include_with_user_lemma: bool = False  # Ignored when card_mode is set
    include_without_user_lemma: bool = True  # Ignored when card_mode is set
    card_mode: Optional[str] = None  # "new" | "learned" | "practice"
    concept_id: Optional[int] = None  # Optional fixed concept ID for single-card lesson
    learning_script_codes: Optional[List[str]] = None  # Optional script codes to include for learning language
    include_theory: bool = False  # Learned/practice lessons also carry a few theory cards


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

