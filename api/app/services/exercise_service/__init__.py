"""Exercise construction and platform exercise config."""

from app.services.exercise_service.service import (
    generate_exercises,
    calculate_cloze_blanks,
)

__all__ = [
    "generate_exercises",
    "calculate_cloze_blanks",
]
