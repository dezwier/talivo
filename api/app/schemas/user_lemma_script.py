"""
User lemma-script statistics schemas.
"""
from datetime import datetime
from typing import Dict, List

from pydantic import BaseModel, Field


class LanguageActivityResponse(BaseModel):
    """Per-language practiced (leitner_bin >= 1) user_lemma_script counts for the current user."""
    counts: Dict[str, int]


class DeleteLanguageProgressResponse(BaseModel):
    """Result of deleting the current user's lemma progress for one language."""
    success: bool = True
    language_code: str
    user_lemma_scripts_deleted: int
    exercises_deleted: int


class LanguageStat(BaseModel):
    """Statistics for a single language."""
    language_code: str
    lemma_count: int
    exercise_count: int
    lesson_count: int
    unique_words_count: int = 0  # Distinct words among graduated terms
    unique_learning_words_count: int = 0  # Distinct words among learning + graduated terms
    cards_made: int = 0  # Total user_lemma_script rows (cards in deck) for this language
    graduated_count: int = 0  # Count of user_lemma_script rows at/above graduation bin


class SummaryStatsResponse(BaseModel):
    """Response for language summary statistics."""
    language_stats: List[LanguageStat]


class LeitnerBinData(BaseModel):
    """Data for a single Leitner bin."""
    bin: int
    count: int
    count_due: int = 0  # Count of rows where next_review_at is before current time
    count_not_due: int = 0  # Count of rows where next_review_at is after current time


class LeitnerDistributionResponse(BaseModel):
    """Response for Leitner bin distribution."""
    language_code: str
    distribution: List[LeitnerBinData]
    new_concepts_count: int = 0  # Concepts (after filter) with no user_lemma_script for this user/language
    first_next_review_at: datetime | None = None  # Earliest next_review_at among not-due rows
    graduation_bin: int = 8
    review_intervals_hours: List[int] = Field(
        default_factory=lambda: [3, 12, 24, 48, 96, 168, 336]
    )
    review_interval_bin_8_plus_hours: int = 672


class PracticeDailyData(BaseModel):
    """Data for practice on a single day."""
    date: str  # ISO format date string (YYYY-MM-DD)
    count: int


class LanguagePracticeData(BaseModel):
    """Practice data for a single language."""
    language_code: str
    daily_data: List[PracticeDailyData]


class PracticeDailyResponse(BaseModel):
    """Response for practice per language per day."""
    language_data: List[LanguagePracticeData]


# Keep old names for backward compatibility
ExerciseDailyData = PracticeDailyData
LanguageExerciseData = LanguagePracticeData
ExercisesDailyResponse = PracticeDailyResponse
