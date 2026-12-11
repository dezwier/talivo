"""On-demand practice sessions and practice-only question top-ups."""
from __future__ import annotations

import logging
import random
from dataclasses import dataclass, field
from typing import Any, Literal, Sequence

from sqlmodel import Session, select

from app.core.database import engine
from app.models.grammar_catalog import (
    GrammarCatalog,
    catalog_has_article,
)
from app.models.grammar_question import GrammarQuestion
from app.models.language import Language
from app.models.user_grammar_question import UserGrammarQuestion
from app.services.concept_service.time_windows import user_today_utc_range
from app.services.grammar_catalog_service.article_versions import (
    default_order,
    pick_article,
    practice_model,
    set_model,
    versions_for,
    versions_of,
)
from app.services.grammar_catalog_service.catalog_version import (
    ensure_user_catalog_pin,
    latest_catalog_model_for_pair,
    overlay_article_by_name,
)
from app.services.grammar_catalog_service.chapters import format_chapters_for_prompt
from app.services.grammar_catalog_service.helpers import (
    feature_article_description,
    feature_article_read,
    feature_article_title,
)
from app.services.grammar_catalog_service.quiz import (
    MAX_PRACTICE_QUESTIONS_PER_ARTICLE,
    QuizValidationError,
    append_practice_questions_for_catalog,
    compact_question_for_prompt,
    count_practice_questions,
    serialize_questions_for_user,
    validate_quiz_payload,
)
from app.services.grammar_catalog_service.quiz_prompt import build_quiz_prompt
from app.services.llm_service import CARD_REASONING, call_llm_json
from app.services.user_grammar_service import user_grammar_map_for_catalogs

logger = logging.getLogger(__name__)

PracticeSessionStatus = Literal["ready", "generating", "exhausted"]

PRACTICE_SESSION_SIZE = 10
PRACTICE_TOP_UP_COUNT = 10
_MAX_OUTPUT_TOKENS = 16384


@dataclass(frozen=True)
class PracticeSessionResult:
    status: PracticeSessionStatus
    questions: list[dict[str, Any]] = field(default_factory=list)
    should_generate: bool = False
    generate_catalog_id: int | None = None
    # The question set (text model) a top-up appends to.
    generate_model: str | None = None


def start_practice_session(
    session: Session,
    *,
    user_id: int,
    catalog_id: int,
    timezone_str: str | None,
    order: Sequence[str] | None = None,
    rng: random.Random | None = None,
) -> PracticeSessionResult:
    """Sample unused-today practice questions from the question set a user with this text
    model ``order`` (default: newest) gets, or signal that a top-up is needed."""
    catalog = session.get(GrammarCatalog, catalog_id)
    if catalog is None or not catalog_has_article(catalog):
        raise ValueError("Grammar article not found")
    model = set_model(session, catalog, order)

    day_start, day_end = user_today_utc_range(timezone_str)
    eligible = _unused_today_practice(
        session,
        user_id=user_id,
        catalog_id=int(catalog_id),
        model=model,
        day_start=day_start,
        day_end=day_end,
    )
    practice_count = count_practice_questions(session, int(catalog_id), model)
    at_cap = practice_count >= MAX_PRACTICE_QUESTIONS_PER_ARTICLE

    if eligible:
        picker = rng or random.Random()
        take = min(PRACTICE_SESSION_SIZE, len(eligible))
        sampled = picker.sample(eligible, k=take)
        sampled.sort(key=lambda row: (row.chapter, row.sort_order, row.id or 0))
        should_generate = len(eligible) < PRACTICE_SESSION_SIZE and not at_cap
        return PracticeSessionResult(
            status="ready",
            questions=serialize_questions_for_user(
                session, sampled, user_id=user_id
            ),
            should_generate=should_generate,
            generate_catalog_id=int(catalog_id) if should_generate else None,
            generate_model=model if should_generate else None,
        )

    if at_cap:
        return PracticeSessionResult(status="exhausted", should_generate=False)
    return PracticeSessionResult(
        status="generating",
        should_generate=True,
        generate_catalog_id=int(catalog_id),
        generate_model=model,
    )


def start_course_practice_session(
    session: Session,
    *,
    user_id: int,
    learning_language_code: str,
    native_language_code: str,
    timezone_str: str | None,
    grammar_catalog_ids: list[int] | None = None,
    order: Sequence[str] | None = None,
    rng: random.Random | None = None,
) -> PracticeSessionResult:
    """Sample unused-today practice from read articles, or top up one at random. Each
    article's questions come from the set a user with this text model ``order`` gets."""
    learning = learning_language_code.strip().lower()
    native = native_language_code.strip().lower()
    if len(learning) < 2 or len(native) < 2:
        return PracticeSessionResult(status="exhausted")

    latest_model = latest_catalog_model_for_pair(
        session,
        native_language_code=native,
        learning_language_code=learning,
    )
    catalog_model = latest_model
    pin = ensure_user_catalog_pin(
        session,
        user_id=user_id,
        native_language_code=native,
        learning_language_code=learning,
    )
    if pin is not None:
        catalog_model = pin.model

    query = (
        select(GrammarCatalog)
        .where(GrammarCatalog.learning_language_code == learning)
        .where(GrammarCatalog.native_language_code == native)
    )
    if catalog_model:
        query = query.where(GrammarCatalog.model == catalog_model)
    elif latest_model is None:
        return PracticeSessionResult(status="exhausted")
    features = list(session.exec(query).all())
    feature_ids = [int(f.id) for f in features if f.id is not None]
    if not feature_ids:
        return PracticeSessionResult(status="exhausted")

    ug_map = user_grammar_map_for_catalogs(
        session,
        user_id=user_id,
        grammar_catalog_ids=feature_ids,
    )
    overlay_by_name = overlay_article_by_name(
        session,
        native_language_code=native,
        learning_language_code=learning,
        names=[f.name for f in features],
    )
    requested_ids = {
        int(catalog_id)
        for catalog_id in (grammar_catalog_ids or [])
        if int(catalog_id) > 0
    }
    source_ids: list[int] = []
    seen_ids: set[int] = set()
    sources: list[GrammarCatalog] = []
    for feature in features:
        source = overlay_by_name.get(feature.name, feature)
        feature_id = int(feature.id) if feature.id is not None else 0
        source_id = int(source.id) if source.id is not None else 0
        if requested_ids and feature_id not in requested_ids and source_id not in requested_ids:
            continue
        if not feature_article_read(
            feature.id,
            catalog_has_article(source),
            ug_map,
        ):
            continue
        if source_id <= 0 or source_id in seen_ids:
            continue
        seen_ids.add(source_id)
        source_ids.append(source_id)
        sources.append(source)
    if not source_ids:
        return PracticeSessionResult(status="exhausted")
    rank = order if order is not None else default_order()
    versions = versions_for(session, sources)
    models = {cid: practice_model(versions.get(cid, []), rank) for cid in source_ids}

    day_start, day_end = user_today_utc_range(timezone_str)
    eligible = _unused_today_practice_for_catalogs(
        session,
        user_id=user_id,
        catalog_models=models,
        day_start=day_start,
        day_end=day_end,
    )
    picker = rng or random.Random()
    if not eligible:
        generate_id = _pick_catalog_for_practice_top_up(session, source_ids, models, picker)
        if generate_id is None:
            return PracticeSessionResult(status="exhausted")
        return PracticeSessionResult(
            status="generating",
            should_generate=True,
            generate_catalog_id=generate_id,
            generate_model=models.get(generate_id),
        )

    sampled = _sample_across_catalogs(eligible, PRACTICE_SESSION_SIZE, picker)
    return PracticeSessionResult(
        status="ready",
        questions=serialize_questions_for_user(
            session, sampled, user_id=user_id
        ),
    )


def _pick_catalog_for_practice_top_up(
    session: Session,
    catalog_ids: list[int],
    models: dict[int, str | None],
    rng: random.Random,
) -> int | None:
    """Random filtered article whose question set still has room for practice-only questions."""
    candidates = [
        catalog_id
        for catalog_id in catalog_ids
        if count_practice_questions(session, catalog_id, models.get(catalog_id))
        < MAX_PRACTICE_QUESTIONS_PER_ARTICLE
    ]
    if not candidates:
        return None
    return int(rng.choice(candidates))


def _sample_across_catalogs(
    questions: list[GrammarQuestion],
    k: int,
    rng: random.Random,
) -> list[GrammarQuestion]:
    """Round-robin sample so a course practice run spreads across read articles."""
    if k <= 0 or not questions:
        return []
    by_catalog: dict[int, list[GrammarQuestion]] = {}
    for question in questions:
        by_catalog.setdefault(int(question.grammar_catalog_id), []).append(question)
    for bucket in by_catalog.values():
        rng.shuffle(bucket)
    catalog_ids = list(by_catalog.keys())
    rng.shuffle(catalog_ids)
    picked: list[GrammarQuestion] = []
    while len(picked) < k:
        progressed = False
        for catalog_id in catalog_ids:
            bucket = by_catalog[catalog_id]
            if not bucket:
                continue
            picked.append(bucket.pop())
            progressed = True
            if len(picked) >= k:
                break
        if not progressed:
            break
    picked.sort(
        key=lambda row: (
            row.grammar_catalog_id,
            row.chapter,
            row.sort_order,
            row.id or 0,
        )
    )
    return picked


def generate_and_append_practice_questions(catalog_id: int, model: str | None = None) -> int:
    """LLM practice-only top-up of ``model``'s question set (None: the set a "newest" user
    sees), made from that model's article. Returns inserts."""
    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        if catalog is None or not catalog_has_article(catalog):
            return 0
        cid = int(catalog.id) if catalog.id is not None else 0
        if cid <= 0:
            return 0
        versions = versions_of(session, catalog)
        model = (model or "").strip() or practice_model(versions, default_order())
        if model is None:
            return 0
        if count_practice_questions(session, cid, model) >= MAX_PRACTICE_QUESTIONS_PER_ARTICLE:
            return 0

        existing_rows = list(
            session.exec(
                select(GrammarQuestion)
                .where(GrammarQuestion.grammar_catalog_id == cid, GrammarQuestion.llm_model == model)
                .order_by(GrammarQuestion.sort_order, GrammarQuestion.id)
            ).all()
        )
        existing = [compact_question_for_prompt(row) for row in existing_rows]
        article = pick_article(versions, [model])
        article_title = (article.title if article is not None else "") or feature_article_title(catalog)
        labeled_body, chapter_count = format_chapters_for_prompt(
            str(article.text if article is not None else catalog.text or ""),
            article_title=article_title,
        )
        t_name = _language_name(session, catalog.learning_language_code)
        n_name = _language_name(session, catalog.native_language_code)
        prompt = build_quiz_prompt(
            t_name=t_name,
            n_name=n_name,
            feature_name=catalog.name,
            feature_description=(article.article_description if article is not None else "")
            or feature_article_description(catalog),
            cefr=catalog.cefr,
            article_title=article_title,
            labeled_body=labeled_body,
            chapter_count=chapter_count,
            question_kinds="practice",
            existing_questions=existing or None,
            target_count=PRACTICE_TOP_UP_COUNT,
        )
        try:
            llm_data, _usage = call_llm_json(
                prompt=prompt,
                max_output_tokens=_MAX_OUTPUT_TOKENS,
                feature="grammar_practice_quiz",
                reasoning=CARD_REASONING,
            )
        except Exception:
            logger.exception(
                "practice quiz LLM failed catalog_id=%s", catalog_id
            )
            return 0
        try:
            quiz = validate_quiz_payload(llm_data, chapter_count=chapter_count)
        except QuizValidationError:
            logger.warning(
                "practice quiz invalid JSON catalog_id=%s", catalog_id
            )
            return 0
        inserted = append_practice_questions_for_catalog(session, catalog, quiz, model=model)
        session.commit()
        return inserted


def _unused_today_practice(
    session: Session,
    *,
    user_id: int,
    catalog_id: int,
    model: str | None,
    day_start: Any,
    day_end: Any,
) -> list[GrammarQuestion]:
    return _unused_today_practice_for_catalogs(
        session,
        user_id=user_id,
        catalog_models={int(catalog_id): model},
        day_start=day_start,
        day_end=day_end,
    )


def _unused_today_practice_for_catalogs(
    session: Session,
    *,
    user_id: int,
    catalog_models: dict[int, str | None],
    day_start: Any,
    day_end: Any,
) -> list[GrammarQuestion]:
    """Practice questions of each catalog row's question set the user has not answered today."""
    catalog_ids = list(catalog_models)
    if not catalog_ids:
        return []
    done_today = select(UserGrammarQuestion.grammar_question_id).where(
        UserGrammarQuestion.user_id == user_id,
        UserGrammarQuestion.answered_at >= day_start,
        UserGrammarQuestion.answered_at < day_end,
    )
    rows = session.exec(
        select(GrammarQuestion).where(
            GrammarQuestion.grammar_catalog_id.in_(catalog_ids),
            GrammarQuestion.kind == "practice",
            GrammarQuestion.id.notin_(done_today),
        )
    ).all()
    return [row for row in rows if row.llm_model == catalog_models.get(int(row.grammar_catalog_id))]


def _language_name(session: Session, code: str | None) -> str:
    normalized = str(code or "").strip().lower()
    if not normalized:
        return ""
    lang = session.get(Language, normalized)
    return lang.name if lang else normalized.upper()
