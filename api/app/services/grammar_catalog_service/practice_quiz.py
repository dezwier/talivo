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
from app.services.grammar_catalog_service.chapters import format_chapters_for_prompt
from app.services.grammar_catalog_service.helpers import (
    feature_article_description,
    feature_article_title,
)
from app.services.grammar_catalog_service.quiz import (
    MAX_PRACTICE_QUESTIONS_PER_ARTICLE,
    QuizValidationError,
    append_practice_questions_for_catalog,
    compact_question_for_prompt,
    count_practice_questions,
    question_to_api_dict,
    validate_quiz_payload,
)
from app.services.grammar_catalog_service.quiz_prompt import build_quiz_prompt
from app.services.llm_service import call_gemini_api
from app.services.platform_config import get_gemini_grammar_article_temperature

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
            questions=[question_to_api_dict(row) for row in sampled],
            should_generate=should_generate,
        )

    if at_cap:
        return PracticeSessionResult(status="exhausted", should_generate=False)
    return PracticeSessionResult(status="generating", should_generate=True)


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
    done_today = select(UserGrammarQuestion.grammar_question_id).where(
        UserGrammarQuestion.user_id == user_id,
        UserGrammarQuestion.answered_at >= day_start,
        UserGrammarQuestion.answered_at < day_end,
    )
    return list(
        session.exec(
            select(GrammarQuestion).where(
                GrammarQuestion.grammar_catalog_id == catalog_id,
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
