"""Default XP rewards and CEFR milestone config for the Progress chapter."""

from __future__ import annotations

from typing import Any

CEFR_BANDS: tuple[str, ...] = ("A1", "A2", "B1", "B2", "C1", "C2")

DEFAULT_XP_REWARDS: dict[str, Any] = {
    "vocabulary": {
        "learn_word_card": 20,
        "word_bin_advance": 10,
        "graduate_word": 30,
        "learn_sentence_card": 40,
        "sentence_bin_advance": 10,
        "graduate_sentence": 60,
    },
    "linguistics": {
        "complete_lesson": 50,
        "standalone_exercise_success": 10,
    },
    "talks": {
        "word_sent": 10,
    },
}


def _default_band() -> dict[str, Any]:
    return {
        "complete_all_words": True,
        "complete_all_lessons": True,
        "successful_exercises": 1000,
        "talks_words": 1000,
    }


def default_cefr_milestones() -> dict[str, Any]:
    return {band: _default_band() for band in CEFR_BANDS}


def default_xp_rewards() -> dict[str, Any]:
    return {
        "vocabulary": dict(DEFAULT_XP_REWARDS["vocabulary"]),
        "linguistics": dict(DEFAULT_XP_REWARDS["linguistics"]),
        "talks": dict(DEFAULT_XP_REWARDS["talks"]),
    }
