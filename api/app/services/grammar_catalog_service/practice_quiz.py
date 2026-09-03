"""On-demand practice sessions and practice-only question top-ups."""
from __future__ import annotations

import logging
import random
import time
from dataclasses import dataclass, field
from typing import Any, Literal

from sqlmodel import Session, select

from app.core.database import engine
from app.models.grammar_catalog import (
    DEFAULT_GRAMMAR_GENERATION_MODEL,
    GrammarCatalog,
    catalog_has_article,
)
from app.models.grammar_question import GrammarQuestion
from app.models.language import Language
from app.models.user_grammar_question import UserGrammarQuestion
from app.services.concept_service.time_windows import user_today_utc_range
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
from app.services.llm_service import call_gemini_api
from app.services.platform_config import get_gemini_grammar_article_temperature
from app.services.user_grammar_service import user_grammar_map_for_catalogs

logger = logging.getLogger(__name__)

PracticeSessionStatus = Literal["ready", "generating", "exhausted"]

PRACTICE_SESSION_SIZE = 10
PRACTICE_TOP_UP_COUNT = 10
PRACTICE_GENERATION_LOCK_TTL_SECONDS = 600
_MAX_OUTPUT_TOKENS = 16384

_IN_PROCESS_LOCKS: dict[int, float] = {}


def practice_generation_job_id(catalog_id: int) -> str:
    return f"grammar-practice-quiz-{int(catalog_id)}"


def practice_generation_lock_key(catalog_id: int) -> str:
    return f"lock:grammar-practice-quiz:{int(catalog_id)}"


@dataclass(frozen=True)
class PracticeSessionResult:
    status: PracticeSessionStatus
    questions: list[dict[str, Any]] = field(default_factory=list)
    should_generate: bool = False
    generate_catalog_id: int | None = None


def try_acquire_in_process_generation_lock(catalog_id: int) -> bool:
    """Best-effort lock when Redis is unset (local/tests)."""
    now = time.monotonic()
    expires_at = _IN_PROCESS_LOCKS.get(int(catalog_id), 0.0)
    if expires_at > now:
        return False
    _IN_PROCESS_LOCKS[int(catalog_id)] = now + PRACTICE_GENERATION_LOCK_TTL_SECONDS
    return True


def release_in_process_generation_lock(catalog_id: int) -> None:
    _IN_PROCESS_LOCKS.pop(int(catalog_id), None)


def start_practice_session(
    session: Session,
    *,
    user_id: int,
    catalog_id: int,
    timezone_str: str | None,
    rng: random.Random | None = None,
) -> PracticeSessionResult:
    """Sample unused-today practice questions, or signal that a top-up is needed."""
    catalog = session.get(GrammarCatalog, catalog_id)
    if catalog is None or not catalog_has_article(catalog):
        raise ValueError("Grammar article not found")

    day_start, day_end = user_today_utc_range(timezone_str)
    eligible = _unused_today_practice(
        session,
        user_id=user_id,
        catalog_id=int(catalog_id),
        day_start=day_start,
        day_end=day_end,
    )
    practice_count = count_practice_questions(session, int(catalog_id))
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
        )

    if at_cap:
        return PracticeSessionResult(status="exhausted", should_generate=False)
    return PracticeSessionResult(
        status="generating",
        should_generate=True,
        generate_catalog_id=int(catalog_id),
    )


def start_course_practice_session(
    session: Session,
    *,
    user_id: int,
    learning_language_code: str,
    native_language_code: str,
    timezone_str: str | None,
    grammar_catalog_ids: list[int] | None = None,
    rng: random.Random | None = None,
) -> PracticeSessionResult:
    """Sample unused-today practice from read articles, or top up one at random."""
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
    if not source_ids:
        return PracticeSessionResult(status="exhausted")

    day_start, day_end = user_today_utc_range(timezone_str)
    eligible = _unused_today_practice_for_catalogs(
        session,
        user_id=user_id,
        catalog_ids=source_ids,
        day_start=day_start,
        day_end=day_end,
    )
    picker = rng or random.Random()
    if not eligible:
        generate_id = _pick_catalog_for_practice_top_up(session, source_ids, picker)
        if generate_id is None:
            return PracticeSessionResult(status="exhausted")
        return PracticeSessionResult(
            status="generating",
            should_generate=True,
            generate_catalog_id=generate_id,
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
    rng: random.Random,
) -> int | None:
    """Random filtered article that still has room for practice-only questions."""
    candidates = [
        catalog_id
        for catalog_id in catalog_ids
        if count_practice_questions(session, catalog_id)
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


def generate_and_append_practice_questions(catalog_id: int) -> int:
    """Gemini practice-only top-up; appends onto the shared bank. Returns inserts."""
    try:
        with Session(engine) as session:
            catalog = session.get(GrammarCatalog, catalog_id)
            if catalog is None or not catalog_has_article(catalog):
                return 0
            cid = int(catalog.id) if catalog.id is not None else 0
            if cid <= 0:
                return 0
            if count_practice_questions(session, cid) >= MAX_PRACTICE_QUESTIONS_PER_ARTICLE:
                return 0

            existing_rows = list(
                session.exec(
                    select(GrammarQuestion)
                    .where(GrammarQuestion.grammar_catalog_id == cid)
                    .order_by(GrammarQuestion.sort_order, GrammarQuestion.id)
                ).all()
            )
            existing = [compact_question_for_prompt(row) for row in existing_rows]
            article_title = feature_article_title(catalog)
            labeled_body, chapter_count = format_chapters_for_prompt(
                str(catalog.text or ""),
                article_title=article_title,
            )
            t_name = _language_name(session, catalog.learning_language_code)
            n_name = _language_name(session, catalog.native_language_code)
            generation_model = str(
                catalog.model or ""
            ).strip() or DEFAULT_GRAMMAR_GENERATION_MODEL
            prompt = build_quiz_prompt(
                t_name=t_name,
                n_name=n_name,
                feature_name=catalog.name,
                feature_description=feature_article_description(catalog),
                cefr=catalog.cefr,
                article_title=article_title,
                labeled_body=labeled_body,
                chapter_count=chapter_count,
                question_kinds="practice",
                existing_questions=existing or None,
                target_count=PRACTICE_TOP_UP_COUNT,
            )
            try:
                llm_data, _usage = call_gemini_api(
                    prompt=prompt,
                    system_instruction=None,
                    model_name=generation_model,
                    temperature=get_gemini_grammar_article_temperature(),
                    max_output_tokens=_MAX_OUTPUT_TOKENS,
                    response_mime_type_json=True,
                )
            except Exception:
                logger.exception(
                    "practice quiz Gemini failed catalog_id=%s", catalog_id
                )
                return 0
            try:
                quiz = validate_quiz_payload(llm_data, chapter_count=chapter_count)
            except QuizValidationError:
                logger.warning(
                    "practice quiz invalid JSON catalog_id=%s", catalog_id
                )
                return 0
            inserted = append_practice_questions_for_catalog(session, catalog, quiz)
            session.commit()
            return inserted
    finally:
        release_in_process_generation_lock(catalog_id)


def _unused_today_practice(
    session: Session,
    *,
    user_id: int,
    catalog_id: int,
    day_start: Any,
    day_end: Any,
) -> list[GrammarQuestion]:
    return _unused_today_practice_for_catalogs(
        session,
        user_id=user_id,
        catalog_ids=[int(catalog_id)],
        day_start=day_start,
        day_end=day_end,
    )


def _unused_today_practice_for_catalogs(
    session: Session,
    *,
    user_id: int,
    catalog_ids: list[int],
    day_start: Any,
    day_end: Any,
) -> list[GrammarQuestion]:
    if not catalog_ids:
        return []
    done_today = select(UserGrammarQuestion.grammar_question_id).where(
        UserGrammarQuestion.user_id == user_id,
        UserGrammarQuestion.answered_at >= day_start,
        UserGrammarQuestion.answered_at < day_end,
    )
    return list(
        session.exec(
            select(GrammarQuestion).where(
                GrammarQuestion.grammar_catalog_id.in_(catalog_ids),
                GrammarQuestion.kind == "practice",
                GrammarQuestion.id.notin_(done_today),
            )
        ).all()
    )


def _language_name(session: Session, code: str | None) -> str:
    normalized = str(code or "").strip().lower()
    if not normalized:
        return ""
    lang = session.get(Language, normalized)
    return lang.name if lang else normalized.upper()
