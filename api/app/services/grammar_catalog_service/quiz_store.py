"""Storing grammar quiz questions: one question set per catalog row and AI text model.

``grammar_question.llm_model`` names the article version (grammar_article.model) a set
belongs to; writing one set never touches another model's set or the answers on it
(article_versions.py has the rules).
"""
from __future__ import annotations

from datetime import datetime
from typing import Any

from sqlalchemy import delete, func
from sqlmodel import Session, select

from app.models.grammar_catalog import DEFAULT_GRAMMAR_GENERATION_MODEL, GrammarCatalog
from app.models.grammar_question import GrammarQuestion
from app.models.user_grammar_question import UserGrammarQuestion
from app.services.grammar_catalog_service.article_versions import (
    generating_model,
    set_model,
    set_quiz_weight,
    versions_of,
)

MAX_PRACTICE_QUESTIONS_PER_ARTICLE = 300

_PAYLOAD_KEYS = ("choices", "correct_id", "pairs", "tokens", "correct", "sentence")


def payload_from_question(item: dict[str, Any]) -> dict[str, Any]:
    """Type-specific fields stored on grammar_question.payload."""
    return {key: item[key] for key in _PAYLOAD_KEYS if key in item}


def _set_filter(catalog_id: int, model: str):
    return (
        GrammarQuestion.grammar_catalog_id == int(catalog_id),
        GrammarQuestion.llm_model == model,
    )


def _delete_question_set(session: Session, catalog_id: int, model: str) -> None:
    """Delete one model's questions of a catalog row and the answers recorded on them."""
    question_ids = list(session.exec(select(GrammarQuestion.id).where(*_set_filter(catalog_id, model))).all())
    if question_ids:
        session.exec(
            delete(UserGrammarQuestion).where(
                UserGrammarQuestion.grammar_question_id.in_(question_ids)
            )
        )
    session.exec(delete(GrammarQuestion).where(*_set_filter(catalog_id, model)))


def _delete_questions_for_catalog_ids(session: Session, catalog_ids: list[int]) -> None:
    """Delete every model's questions of these catalog rows and their answers."""
    if not catalog_ids:
        return
    question_ids = list(
        session.exec(select(GrammarQuestion.id).where(GrammarQuestion.grammar_catalog_id.in_(catalog_ids))).all()
    )
    if question_ids:
        session.exec(delete(UserGrammarQuestion).where(UserGrammarQuestion.grammar_question_id.in_(question_ids)))
    session.exec(delete(GrammarQuestion).where(GrammarQuestion.grammar_catalog_id.in_(catalog_ids)))


def _target_model(session: Session, catalog: GrammarCatalog, model: str | None) -> str:
    """The question set to write: ``model``, else the one a "newest" user sees, else the current model's."""
    return (model or "").strip() or set_model(session, catalog) or generating_model()


def _record_weight(session: Session, catalog: GrammarCatalog, model: str, weight: str | None) -> None:
    set_quiz_weight(session, catalog, model, weight)
    if not versions_of(session, catalog):  # no article: keep the flag on the catalog row
        catalog.quiz_weight = weight
        session.add(catalog)


def clear_quiz_for_catalog(session: Session, catalog: GrammarCatalog, *, model: str) -> None:
    """Drop ``model``'s quiz (questions, their answers, weight) so the quiz cron refills it.
    Other models' quizzes stay."""
    if catalog.id is not None:
        _delete_question_set(session, int(catalog.id), model)
    _record_weight(session, catalog, model, None)


def _new_question_row(
    item: dict[str, Any],
    *,
    catalog_id: int,
    model_name: str,
    llm_model: str,
    slug: str,
    sort_order: int,
    kind: str | None,
) -> GrammarQuestion:
    return GrammarQuestion(
        grammar_catalog_id=catalog_id,
        slug=slug,
        model=model_name,
        llm_model=llm_model,
        time_inserted=datetime.utcnow(),
        sort_order=sort_order,
        chapter=int(item.get("chapter") or 0),
        type=str(item.get("type") or ""),
        kind=kind,
        prompt=str(item.get("prompt") or ""),
        explain=str(item.get("explain") or ""),
        payload=payload_from_question(item),
    )


def replace_quiz_for_catalog(
    session: Session,
    catalog: GrammarCatalog,
    quiz: dict[str, Any],
    *,
    model: str | None = None,
) -> None:
    """Replace ``model``'s question set for one catalog row from a validated quiz dict
    (default: the set a "newest" user sees). Other models' sets stay.

    Drops that set's questions and the answers recorded against them. Use
    ``insert_quiz_for_catalog`` unless the old bank is genuinely stale.
    """
    catalog_id = catalog.id
    if catalog_id is None:
        raise ValueError("catalog must be persisted before storing a quiz")
    llm_model = _target_model(session, catalog, model)
    _delete_question_set(session, int(catalog_id), llm_model)
    _record_weight(session, catalog, llm_model, str(quiz.get("weight") or "standard"))
    model_name = str(catalog.model or DEFAULT_GRAMMAR_GENERATION_MODEL)
    for index, item in enumerate(quiz.get("questions") or []):
        if not isinstance(item, dict):
            continue
        slug = str(item.get("id") or "").strip()
        if not slug:
            continue
        session.add(
            _new_question_row(
                item,
                catalog_id=int(catalog_id),
                model_name=model_name,
                llm_model=llm_model,
                slug=slug,
                sort_order=index,
                kind=str(item.get("kind") or "").strip() or None,
            )
        )


def insert_quiz_for_catalog(
    session: Session,
    catalog: GrammarCatalog,
    quiz: dict[str, Any],
    *,
    model: str | None = None,
) -> int:
    """Add a generated quiz onto ``model``'s question set (default: the set a "newest" user
    sees) and set its ``quiz_weight``.

    Keeps whatever is already there — practice top-ups can have populated the
    set while ``quiz_weight`` was still null — so answer history survives.
    Skips duplicate slugs. Returns inserts.
    """
    catalog_id = catalog.id
    if catalog_id is None:
        raise ValueError("catalog must be persisted before storing a quiz")
    cid = int(catalog_id)
    llm_model = _target_model(session, catalog, model)
    _record_weight(session, catalog, llm_model, str(quiz.get("weight") or "standard"))
    existing_slugs = set(session.exec(select(GrammarQuestion.slug).where(*_set_filter(cid, llm_model))).all())
    max_sort = session.exec(
        select(func.max(GrammarQuestion.sort_order)).where(*_set_filter(cid, llm_model))
    ).one()
    next_order = int(max_sort if max_sort is not None else -1) + 1
    inserted = 0
    model_name = str(catalog.model or DEFAULT_GRAMMAR_GENERATION_MODEL)
    for item in quiz.get("questions") or []:
        if not isinstance(item, dict):
            continue
        slug = str(item.get("id") or "").strip()
        if not slug or slug in existing_slugs:
            continue
        session.add(
            _new_question_row(
                item,
                catalog_id=cid,
                model_name=model_name,
                llm_model=llm_model,
                slug=slug,
                sort_order=next_order,
                kind=str(item.get("kind") or "").strip() or None,
            )
        )
        existing_slugs.add(slug)
        next_order += 1
        inserted += 1
    return inserted


def compact_question_for_prompt(row: GrammarQuestion) -> dict[str, Any]:
    """Slug/type/kind/chapter/prompt only — enough to avoid duplicate top-ups."""
    return {
        "slug": row.slug,
        "type": row.type,
        "kind": str(row.kind or "").strip() or "theory",
        "chapter": row.chapter,
        "prompt": row.prompt,
    }


def count_practice_questions(session: Session, catalog_id: int, model: str | None = None) -> int:
    """Practice questions in ``model``'s set of a catalog row (default: the set a "newest" user sees)."""
    if model is None:
        catalog = session.get(GrammarCatalog, int(catalog_id))
        if catalog is None:
            return 0
        model = _target_model(session, catalog, None)
    value = session.exec(
        select(func.count())
        .select_from(GrammarQuestion)
        .where(*_set_filter(int(catalog_id), model), GrammarQuestion.kind == "practice")
    ).one()
    return int(value or 0)


def append_practice_questions_for_catalog(
    session: Session,
    catalog: GrammarCatalog,
    quiz: dict[str, Any],
    *,
    model: str | None = None,
    max_practice: int = MAX_PRACTICE_QUESTIONS_PER_ARTICLE,
) -> int:
    """Append practice questions onto ``model``'s set (default: the set a "newest" user sees).
    Does not replace or change quiz_weight.

    Skips duplicate slugs and stops at ``max_practice`` practice rows. Returns inserts.
    """
    catalog_id = catalog.id
    if catalog_id is None:
        raise ValueError("catalog must be persisted before storing a quiz")
    cid = int(catalog_id)
    llm_model = _target_model(session, catalog, model)
    existing_slugs = set(session.exec(select(GrammarQuestion.slug).where(*_set_filter(cid, llm_model))).all())
    practice_count = count_practice_questions(session, cid, llm_model)
    room = max(0, int(max_practice) - practice_count)
    if room <= 0:
        return 0
    max_sort = session.exec(
        select(func.max(GrammarQuestion.sort_order)).where(*_set_filter(cid, llm_model))
    ).one()
    next_order = int(max_sort if max_sort is not None else -1) + 1
    inserted = 0
    model_name = str(catalog.model or DEFAULT_GRAMMAR_GENERATION_MODEL)
    for item in quiz.get("questions") or []:
        if inserted >= room:
            break
        if not isinstance(item, dict):
            continue
        slug = str(item.get("id") or "").strip()
        if not slug or slug in existing_slugs:
            continue
        session.add(
            _new_question_row(
                item,
                catalog_id=cid,
                model_name=model_name,
                llm_model=llm_model,
                slug=slug,
                sort_order=next_order,
                kind="practice",
            )
        )
        existing_slugs.add(slug)
        next_order += 1
        inserted += 1
    return inserted
