"""CEFR progress: skill XP levels and overall CEFR milestones."""

from app.services.cefr_progress_service.queries import credited_communication_words
from app.services.cefr_progress_service.service import (
    build_cefr_progress_response,
    build_skill_progress,
)
from app.services.cefr_progress_service.thresholds import (
    CEFR_LEVELS,
    NEXT_CEFR,
    TRACK_COMMUNICATION,
    TRACK_THEORY,
    TRACK_VOCABULARY,
)
from app.services.cefr_progress_service.xp_curve import (
    MAX_LEVEL,
    level_for_xp,
    xp_for_level,
    xp_progress_parts,
)

__all__ = [
    "CEFR_LEVELS",
    "MAX_LEVEL",
    "NEXT_CEFR",
    "TRACK_COMMUNICATION",
    "TRACK_THEORY",
    "TRACK_VOCABULARY",
    "build_cefr_progress_response",
    "build_skill_progress",
    "credited_communication_words",
    "level_for_xp",
    "xp_for_level",
    "xp_progress_parts",
]
