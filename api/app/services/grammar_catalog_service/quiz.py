"""Validate and normalize grammar-article quiz JSON from the LLM."""
from __future__ import annotations

import random
from typing import Any, Sequence

from sqlmodel import Session, select

from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_question import GrammarQuestion
from app.services.grammar_catalog_service.article_versions import (
    default_order,
    pick_quiz,
    versions_of,
)
from app.services.grammar_catalog_service.helpers import feature_article_title
from app.services.grammar_catalog_service.quiz_store import (  # noqa: F401 — re-exported
    MAX_PRACTICE_QUESTIONS_PER_ARTICLE,
    append_practice_questions_for_catalog,
    clear_quiz_for_catalog,
    compact_question_for_prompt,
    count_practice_questions,
    insert_quiz_for_catalog,
    payload_from_question,
    replace_quiz_for_catalog,
)

QUIZ_VERSION = 1
QUIZ_WEIGHTS = frozenset({"none", "light", "standard", "heavy"})
QUIZ_TYPES = frozenset({"mcq", "match", "order", "close"})
QUIZ_KINDS = frozenset({"theory", "practice"})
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

    A bare list of questions is accepted as the default-weight bank; the model
    drops the `{"weight": ..., "questions": [...]}` wrapper often enough that
    rejecting it just costs an LLM call.
    """
    if isinstance(data, list):
        data = {"weight": "standard", "questions": data}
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
        parsed = parse_question(item, max_chapter=max_chapter, seen_ids=seen_ids)
        if parsed is None:
            continue
        chapter = int(parsed["chapter"])
        used = per_chapter.get(chapter, 0)
        if used >= MAX_QUESTIONS_PER_CHAPTER:
            continue
        per_chapter[chapter] = used + 1
        questions.append(parsed)

    questions = _sort_questions_for_store(questions)

    if not questions:
        if weight != "none":
            raise QuizValidationError("non-none weight requires at least one valid question")
        return {"version": QUIZ_VERSION, "weight": "none", "questions": []}

    if weight == "none":
        weight = "standard"
    return {"version": QUIZ_VERSION, "weight": weight, "questions": questions}


def parse_question(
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
    elif qtype == "close":
        payload = _parse_close(item)
    else:
        payload = _parse_order(item)
    if payload is None:
        return None

    seen_ids.add(qid)
    out: dict[str, Any] = {
        "id": qid,
        "chapter": chapter,
        "type": qtype,
        "kind": _parse_kind(item, qtype=qtype),
        "prompt": prompt,
        "explain": explain,
    }
    out.update(payload)
    return out


_parse_question = parse_question


def _parse_kind(item: dict[str, Any], *, qtype: str) -> str:
    if qtype == "close":
        return "practice"
    raw = str(item.get("kind") or "").strip().lower()
    if raw in QUIZ_KINDS:
        return raw
    if qtype == "order":
        return "practice"
    return "theory"


def _sort_questions_for_store(questions: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Theory first, then practice; chapter order within each kind."""

    def sort_key(pair: tuple[int, dict[str, Any]]) -> tuple[int, int, int]:
        index, item = pair
        kind = str(item.get("kind") or "theory").strip().lower()
        kind_rank = 0 if kind == "theory" else 1
        chapter = int(item.get("chapter") or 0)
        return (kind_rank, chapter, index)

    return [item for _, item in sorted(enumerate(questions), key=sort_key)]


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
    # Models often emit the correct choice first; shuffle so clients are not
    # biased even before the Flutter shuffle runs.
    random.shuffle(choices)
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


_CLOSE_BLANK = "___"


def _parse_close(item: dict[str, Any]) -> dict[str, Any] | None:
    sentence = str(item.get("sentence") or "").strip()
    correct_raw = item.get("correct")
    if isinstance(correct_raw, list):
        return None
    correct = str(correct_raw or "").strip()
    if not sentence or not correct:
        return None
    if sentence.count(_CLOSE_BLANK) != 1:
        return None
    return {"sentence": sentence, "correct": correct}


def question_to_api_dict(
    row: GrammarQuestion,
    *,
    liked: bool = False,
    disliked: bool = False,
) -> dict[str, Any]:
    """Serialize a grammar_question row for the article quiz payload."""
    out: dict[str, Any] = {
        "id": row.id,
        "slug": row.slug,
        "chapter": row.chapter,
        "type": row.type,
        "prompt": row.prompt,
        "explain": row.explain,
    }
    kind = str(row.kind or "").strip()
    if kind:
        out["kind"] = kind
    if isinstance(row.payload, dict):
        out.update(row.payload)
    out["liked"] = bool(liked)
    out["disliked"] = bool(disliked)
    return out


def serialize_questions_for_user(
    session: Session,
    rows: list[GrammarQuestion],
    *,
    user_id: int | None = None,
) -> list[dict[str, Any]]:
    """Serialize questions and attach this user's latest liked/disliked flags."""
    feedback: dict[int, tuple[bool, bool]] = {}
    if user_id is not None:
        from app.services.user_grammar_service import latest_question_feedback

        feedback = latest_question_feedback(
            session,
            user_id=int(user_id),
            question_ids=[int(row.id) for row in rows if row.id is not None],
        )
    titles = _article_meta_for_questions(session, rows)
    out: list[dict[str, Any]] = []
    for row in rows:
        liked, disliked = feedback.get(int(row.id or 0), (False, False))
        item = question_to_api_dict(row, liked=liked, disliked=disliked)
        item["grammar_catalog_id"] = int(row.grammar_catalog_id)
        title, cefr = titles.get(int(row.grammar_catalog_id), ("", ""))
        if title:
            item["article_title"] = title
        if cefr:
            item["cefr"] = cefr
        out.append(item)
    return out


def _article_meta_for_questions(
    session: Session, rows: list[GrammarQuestion]
) -> dict[int, tuple[str, str]]:
    catalog_ids = {int(row.grammar_catalog_id) for row in rows}
    if not catalog_ids:
        return {}
    catalogs = session.exec(
        select(GrammarCatalog).where(GrammarCatalog.id.in_(catalog_ids))
    ).all()
    return {
        int(catalog.id): (
            feature_article_title(catalog),
            str(catalog.cefr or "").strip(),
        )
        for catalog in catalogs
        if catalog.id is not None
    }


def assemble_quiz_for_catalog(
    session: Session,
    catalog: GrammarCatalog,
    *,
    user_id: int | None = None,
    order: Sequence[str] | None = None,
) -> dict[str, Any] | None:
    """Rebuild the article `quiz` object of the question set a user with this text model
    ``order`` gets (default: newest), or None if the quiz cron has not run."""
    versions = versions_of(session, catalog)
    picked = pick_quiz(versions, order if order is not None else default_order())
    if picked is not None:
        weight, llm_model = picked.quiz_weight, picked.model
    elif not versions and catalog.quiz_weight is not None:  # a quiz without an article
        weight, llm_model = catalog.quiz_weight, None
    else:
        return None
    catalog_id = catalog.id
    if catalog_id is None:
        return {"version": QUIZ_VERSION, "weight": weight, "questions": []}
    query = select(GrammarQuestion).where(GrammarQuestion.grammar_catalog_id == int(catalog_id))
    if llm_model is not None:
        query = query.where(GrammarQuestion.llm_model == llm_model)
    rows = list(session.exec(query.order_by(GrammarQuestion.sort_order, GrammarQuestion.id)).all())
    return {
        "version": QUIZ_VERSION,
        "weight": weight,
        "questions": serialize_questions_for_user(
            session, rows, user_id=user_id
        ),
    }
