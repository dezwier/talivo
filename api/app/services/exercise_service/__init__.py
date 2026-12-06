"""Exercise construction and platform exercise config."""

from app.services.exercise_service.service import (
    calculate_cloze_blanks,
    generate_exercises,
)

__all__ = [
    "generate_exercises",
    "calculate_cloze_blanks",
]
