"""Validate and normalize grammar-article quiz JSON from Gemini."""
from __future__ import annotations

from typing import Any

QUIZ_VERSION = 1
QUIZ_WEIGHTS = frozenset({"none", "light", "standard", "heavy"})
QUIZ_TYPES = frozenset({"mcq", "match", "order"})
MAX_QUESTIONS_PER_CHAPTER = 15
MAX_QUESTIONS_PER_ARTICLE = 40


class QuizValidationError(ValueError):
    """Raised when a quiz payload cannot be stored."""


def validate_quiz_payload(
    data: object,
    *,
    chapter_count: int,
) -> dict[str, Any]:
    """Return a stored quiz dict, or raise QuizValidationError.

    `chapter_count` is the number of markdown chapters (1-based last chapter
    index). `chapter` 0 is the intro/preamble.
    """
    if not isinstance(data, dict):
        raise QuizValidationError("quiz root must be an object")

    weight = str(data.get("weight") or "standard").strip().lower()
    if weight not in QUIZ_WEIGHTS:
        raise QuizValidationError(f"invalid weight {weight!r}")

    raw_questions = data.get("questions")
    if raw_questions is None:
        raw_questions = []
    if not isinstance(raw_questions, list):
        raise QuizValidationError("questions must be a list")

    max_chapter = max(0, int(chapter_count))
    seen_ids: set[str] = set()
    per_chapter: dict[int, int] = {}
    questions: list[dict[str, Any]] = []

    for item in raw_questions:
        if len(questions) >= MAX_QUESTIONS_PER_ARTICLE:
            break
        parsed = _parse_question(item, max_chapter=max_chapter, seen_ids=seen_ids)
        if parsed is None:
            continue
        chapter = int(parsed["chapter"])
        used = per_chapter.get(chapter, 0)
        if used >= MAX_QUESTIONS_PER_CHAPTER:
            continue
        per_chapter[chapter] = used + 1
        questions.append(parsed)

    if not questions:
        if weight != "none":
            raise QuizValidationError("non-none weight requires at least one valid question")
        return {"version": QUIZ_VERSION, "weight": "none", "questions": []}

    if weight == "none":
        weight = "standard"
    return {"version": QUIZ_VERSION, "weight": weight, "questions": questions}


def _parse_question(
    item: object,
    *,
    max_chapter: int,
    seen_ids: set[str],
) -> dict[str, Any] | None:
    if not isinstance(item, dict):
        return None
    qid = str(item.get("id") or "").strip()
    qtype = str(item.get("type") or "").strip().lower()
    prompt = str(item.get("prompt") or "").strip()
    explain = str(item.get("explain") or "").strip()
    if not qid or qid in seen_ids:
        return None
    if qtype not in QUIZ_TYPES or not prompt:
        return None
    try:
        chapter = int(item.get("chapter"))
    except (TypeError, ValueError):
        return None
    if chapter < 0 or chapter > max_chapter:
        return None

    payload: dict[str, Any] | None
    if qtype == "mcq":
        payload = _parse_mcq(item)
    elif qtype == "match":
        payload = _parse_match(item)
    else:
        payload = _parse_order(item)
    if payload is None:
        return None

    seen_ids.add(qid)
    out: dict[str, Any] = {
        "id": qid,
        "chapter": chapter,
        "type": qtype,
        "prompt": prompt,
        "explain": explain,
    }
    out.update(payload)
    return out


def _parse_mcq(item: dict[str, Any]) -> dict[str, Any] | None:
    choices_raw = item.get("choices")
    correct_id = str(item.get("correct_id") or "").strip()
    if not isinstance(choices_raw, list) or len(choices_raw) != 4 or not correct_id:
        return None
    choices: list[dict[str, str]] = []
    ids: set[str] = set()
    for choice in choices_raw:
        if not isinstance(choice, dict):
            return None
        cid = str(choice.get("id") or "").strip()
        text = str(choice.get("text") or "").strip()
        if not cid or not text or cid in ids:
            return None
        ids.add(cid)
        choices.append({"id": cid, "text": text})
    if correct_id not in ids:
        return None
    return {"choices": choices, "correct_id": correct_id}


def _parse_match(item: dict[str, Any]) -> dict[str, Any] | None:
    pairs_raw = item.get("pairs")
    if not isinstance(pairs_raw, list) or not 3 <= len(pairs_raw) <= 4:
        return None
    pairs: list[dict[str, str]] = []
    lefts: set[str] = set()
    rights: set[str] = set()
    for pair in pairs_raw:
        if not isinstance(pair, dict):
            return None
        left = str(pair.get("left") or "").strip()
        right = str(pair.get("right") or "").strip()
        if not left or not right or left in lefts or right in rights:
            return None
        lefts.add(left)
        rights.add(right)
        pairs.append({"left": left, "right": right})
    return {"pairs": pairs}


def _parse_order(item: dict[str, Any]) -> dict[str, Any] | None:
    tokens_raw = item.get("tokens")
    correct_raw = item.get("correct")
    if not isinstance(tokens_raw, list) or not isinstance(correct_raw, list):
        return None
    if not 3 <= len(tokens_raw) <= 6 or len(tokens_raw) != len(correct_raw):
        return None
    tokens = [str(t).strip() for t in tokens_raw]
    correct = [str(t).strip() for t in correct_raw]
    if any(not t for t in tokens) or any(not t for t in correct):
        return None
    if sorted(tokens) != sorted(correct):
        return None
    return {"tokens": tokens, "correct": correct}
