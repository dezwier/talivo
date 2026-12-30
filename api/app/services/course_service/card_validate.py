"""
Check a model's theory card: the front against the A7 limits, each question by its type (question_parse).
"""
from dataclasses import dataclass
from typing import Any

from app.schemas.course import TheoryCardContent
from app.services.course_service import limits
from app.services.course_service.content import CardContentError, parse_card_content
from app.services.course_service.printable import is_printable
from app.services.course_service.question_parse import parse_question


@dataclass
class ValidCard:
    content: TheoryCardContent
    questions: list[dict[str, Any]]


def validate_card_payload(data: object) -> ValidCard:
    """The card's content and its valid questions (at most 12, each with ``printable``).

    Broken and duplicate questions are dropped; every front problem and too few questions are
    reported together in one ``CardContentError``.
    """
    problems: list[str] = []
    content = None
    try:
        content = parse_card_content(data)
    except CardContentError as exc:
        problems.extend(exc.problems)
    raw = data.get("questions") if isinstance(data, dict) else None
    items = raw if isinstance(raw, list) else []
    low, high = limits.QUESTIONS
    seen: set[str] = set()
    questions: list[dict[str, Any]] = []
    for item in items:
        if len(questions) >= high:
            break
        if not isinstance(item, dict):
            continue
        parsed = parse_question(item, seen_ids=seen)
        if parsed is not None:
            parsed["printable"] = is_printable(parsed)
            questions.append(parsed)
    if len(questions) < low:
        problems.append(
            f"{len(questions)} valid questions of {len(items)}: at least {low} are needed "
            "(unique id, a type of mcq/close/match/order with its fields, a prompt that names what it asks "
            'about, never "this pattern" or "this rule")'
        )
    if not any(q.get("kind") == "theory" for q in questions):
        problems.append('no valid question of kind "theory": at least one theory question is needed')
    if problems or content is None:
        raise CardContentError(problems)
    return ValidCard(content=content, questions=questions)
