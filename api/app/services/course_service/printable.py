"""
Which questions fit the printed card.
"""
from typing import Any, Mapping

from app.services.course_service import limits


def is_printable(question: Mapping[str, Any]) -> bool:
    """A multiple choice or fill-in question short enough for an A7 card."""
    if len(str(question.get("prompt", ""))) > limits.PRINT_PROMPT_MAX:
        return False
    kind = question.get("type")
    if kind == "mcq":
        choices = question.get("choices") or []
        return bool(choices) and all(len(str(c.get("text", ""))) <= limits.PRINT_CHOICE_MAX for c in choices)
    if kind == "close":
        return len(str(question.get("sentence", ""))) <= limits.PRINT_SENTENCE_MAX
    return False
