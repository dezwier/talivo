"""CEFR thresholds for the three progress tracks.

Single source of truth: the API returns these maps so the app never hardcodes
them. Thresholds are cumulative — reaching a level's value earns that level.
"""

from typing import Dict, Optional, Tuple

CEFR_LEVELS: Tuple[str, ...] = ("A1", "A2", "B1", "B2", "C1", "C2")

TRACK_VOCABULARY = "vocabulary"
TRACK_THEORY = "theory"
TRACK_COMMUNICATION = "communication"

# Distinct mastered (graduated) words. Doubling scale.
VOCABULARY_THRESHOLDS: Dict[str, int] = {
    "A1": 500,
    "A2": 1000,
    "B1": 2000,
    "B2": 4000,
    "C1": 8000,
    "C2": 16000,
}

# Successful quiz attempts: 1000 per level.
THEORY_THRESHOLDS: Dict[str, int] = {
    level: 1000 * (index + 1) for index, level in enumerate(CEFR_LEVELS)
}

# Credited words in sent messages: 1000 per level.
COMMUNICATION_THRESHOLDS: Dict[str, int] = {
    level: 1000 * (index + 1) for index, level in enumerate(CEFR_LEVELS)
}

TRACK_THRESHOLDS: Dict[str, Dict[str, int]] = {
    TRACK_VOCABULARY: VOCABULARY_THRESHOLDS,
    TRACK_THEORY: THEORY_THRESHOLDS,
    TRACK_COMMUNICATION: COMMUNICATION_THRESHOLDS,
}


def resolve_level(
    value: int,
    thresholds: Dict[str, int],
) -> Tuple[Optional[str], Optional[str], Optional[int]]:
    """Return ``(level, next_level, next_threshold)`` for ``value``.

    ``level`` is None below the first threshold; ``next_level`` and
    ``next_threshold`` are None once the highest level is reached.
    """
    level: Optional[str] = None
    for candidate in CEFR_LEVELS:
        threshold = thresholds.get(candidate)
        if threshold is None:
            continue
        if value >= threshold:
            level = candidate
        else:
            return level, candidate, threshold
    return level, None, None
