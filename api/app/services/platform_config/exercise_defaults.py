"""Default exercise flow configs (code fallback when no DB override)."""
from __future__ import annotations

from typing import Any

from app.models.enums import ExerciseType

NEW_CARDS_EXERCISE_CONFIG: list[dict[str, Any]] = [
    {
        "types": [ExerciseType.DISCOVERY.value],
        "per_concept": True,
        "parameters": None,
    },
    {
        "types": [ExerciseType.SUMMARY.value],
        "per_concept": False,
        "parameters": None,
    },
    {
        "types": [ExerciseType.MATCH_INFO_IMAGE.value],
        "per_concept": True,
        "parameters": None,
    },
    {
        "types": [
            ExerciseType.MATCH_AUDIO_IMAGE.value,
            ExerciseType.MATCH_IMAGE_INFO.value,
            ExerciseType.MATCH_IMAGE_AUDIO.value,
        ],
        "per_concept": True,
        "parameters": None,
    },
    {
        "types": [ExerciseType.SCAFFOLD_FROM_IMAGE.value],
        "per_concept": True,
        "parameters": None,
    },
    {
        "types": [ExerciseType.CLOSE_EXERCISE.value],
        "per_concept": True,
        "parameters": {"blankPercentage": 0.50},
    },
]

LEARNED_CARDS_EXERCISE_CONFIG: list[dict[str, Any]] = [
    {
        "types": [ExerciseType.CLOSE_FREE_EXERCISE.value],
        "per_concept": True,
        "parameters": None,
    },
]

PRACTICE_SWIPE_EXERCISE_CONFIG: list[dict[str, Any]] = [
    {
        "types": [ExerciseType.SWIPE_EXERCISE.value],
        "per_concept": True,
        "parameters": None,
    },
]

DRAWER_SINGLE_EXERCISE_CONFIG: list[dict[str, Any]] = [
    {
        "types": [ExerciseType.DISCOVERY.value],
        "per_concept": True,
        "parameters": None,
    },
    {
        "types": [ExerciseType.SCAFFOLD_FROM_IMAGE.value],
        "per_concept": True,
        "parameters": None,
    },
    {
        "types": [ExerciseType.CLOSE_EXERCISE.value],
        "per_concept": True,
        "parameters": {"blankPercentage": 0.5},
    },
]

EXERCISE_FLOW_NAMES = ("new", "learned", "practice_swipe", "drawer_single")


def default_exercise_flows() -> dict[str, list[dict[str, Any]]]:
    return {
        "new": NEW_CARDS_EXERCISE_CONFIG,
        "learned": LEARNED_CARDS_EXERCISE_CONFIG,
        "practice_swipe": PRACTICE_SWIPE_EXERCISE_CONFIG,
        "drawer_single": DRAWER_SINGLE_EXERCISE_CONFIG,
    }
