"""
Which questions fit the printed card, and the two printed on it.
"""
from typing import Any, Mapping, Sequence

from app.models.models import TheoryQuestion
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


def print_questions(questions: Sequence[TheoryQuestion]) -> list[TheoryQuestion]:
    """First a theory question, then a practice one (a close before an mcq)."""
    pool = sorted((q for q in questions if q.printable and q.retired_at is None), key=lambda q: q.sort_order)
    theory = next((q for q in pool if q.kind == "theory"), None)
    practice = next((q for q in pool if q.kind == "practice" and q.type == "close"), None) or next(
        (q for q in pool if q.kind == "practice"), None
    )
    picked = [q for q in (theory, practice) if q is not None]
    for q in pool:
        if len(picked) >= limits.PRINT_QUESTIONS:
            break
        if q not in picked:
            picked.append(q)
    return picked[: limits.PRINT_QUESTIONS]
