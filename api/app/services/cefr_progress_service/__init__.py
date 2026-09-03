"""CEFR progress tracks: vocabulary, theory, and communication mastery."""

from app.services.cefr_progress_service.queries import (
    count_communication_words,
    count_mastered_words,
    count_successful_quiz_attempts,
    credited_communication_words,
)
from app.services.cefr_progress_service.service import (
    build_cefr_progress_response,
    build_track_progress,
)
from app.services.cefr_progress_service.thresholds import (
    CEFR_LEVELS,
    COMMUNICATION_THRESHOLDS,
    THEORY_THRESHOLDS,
    TRACK_COMMUNICATION,
    TRACK_THEORY,
    TRACK_THRESHOLDS,
    TRACK_VOCABULARY,
    VOCABULARY_THRESHOLDS,
    resolve_level,
)

__all__ = [
    "CEFR_LEVELS",
    "COMMUNICATION_THRESHOLDS",
    "THEORY_THRESHOLDS",
    "TRACK_COMMUNICATION",
    "TRACK_THEORY",
    "TRACK_THRESHOLDS",
    "TRACK_VOCABULARY",
    "VOCABULARY_THRESHOLDS",
    "build_cefr_progress_response",
    "build_track_progress",
    "count_communication_words",
    "count_mastered_words",
    "count_successful_quiz_attempts",
    "credited_communication_words",
    "resolve_level",
]
