"""
Check a model's theory card: the front against the A7 limits, each question by its type (question_parse).
"""
from dataclasses import dataclass
from typing import Any, Optional

from app.schemas.course import TheoryCardContent
from app.services.course_service import limits
from app.services.course_service.content import CardContentError, parse_card_content
from app.services.course_service.printable import is_printable
from app.services.course_service.question_parse import parse_question
from app.services.course_service.readings import (
    content_texts,
    given_readings,
    question_texts,
    stored_readings,
)


@dataclass
class ValidCard:
    content: TheoryCardContent
    questions: list[dict[str, Any]]


def _readings(data: object, content: TheoryCardContent, questions: list[dict[str, Any]], language: str,
              problems: list[str]) -> dict[str, str]:
    """The model's readings of the card's own texts; an example without one is a problem."""
    raw = data.get("readings") if isinstance(data, dict) else None
    texts = content_texts(content)
    for q in questions:
        texts += [t for t in question_texts(q["prompt"], q.get("explain", ""), q) if t not in texts]
    readings = stored_readings(given_readings(raw), language, texts)
    unread = [e.text for e in content.examples if e.text.strip() in texts and e.text.strip() not in readings]
    if not isinstance(raw, dict):
        problems.append('readings is missing: an object of each text of the card in the learned language '
                        'and how it is read in Latin letters')
    elif unread:
        problems.append(
            "no reading in readings for: " + "; ".join(unread) + " (the key is the text exactly as on the card)"
        )
    return readings


def validate_card_payload(data: object, reading_language: Optional[str] = None) -> ValidCard:
    """The card's content and its valid questions (at most 12, each with ``printable``).

    Broken and duplicate questions are dropped; every front problem and too few questions are
    reported together in one ``CardContentError``. With ``reading_language`` (the pair's learned
    language when the model writes its readings) the content holds the readings of the card and
    its questions; readings a model gave unasked are dropped.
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
    if content is not None and reading_language:
        content.readings = _readings(data, content, questions, reading_language, problems)
    if problems or content is None:
        raise CardContentError(problems)
    return ValidCard(content=content, questions=questions)
