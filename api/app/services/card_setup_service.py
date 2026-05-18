"""
Orchestrates post-create card setup: lemma jobs per language + grammar breakdown.

Tracks progress in Redis (or in-memory when Redis is unset). Consumes one daily card
quota only when all required steps succeed.
"""
from __future__ import annotations

import asyncio
import json
import logging
from typing import Any, Dict, List, Optional, Tuple

from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept import Concept
from app.models.models import Lemma, User
from app.services import job_queue as jq
from app.services.concept_service import (
    get_daily_concept_creation_count,
    get_daily_concept_limit,
    log_concept_creation_for_quota,
)
from app.services.grammar_breakdown_service import get_existing_breakdown, get_or_create_breakdown
from app.services.job_status_contract import CARD_SETUP_TTL, card_setup_key
from app.services.subscription_service import is_user_subscriber

logger = logging.getLogger(__name__)

# concept_id -> setup dict (dev / no Redis)
_memory_setups: Dict[int, Dict[str, Any]] = {}

GB_STATUS_PENDING = "pending"
GB_STATUS_PROCESSING = "processing"
GB_STATUS_COMPLETED = "completed"
GB_STATUS_FAILED = "failed"
GB_STATUS_SKIPPED = "skipped"

LEMMA_TERMINAL = frozenset({"completed", "failed", "not_found"})


def _new_setup(
    *,
    concept_id: int,
    user_id: int,
    lemma_jobs: Dict[str, str],
    languages: List[str],
    charge_quota_on_success: bool,
) -> Dict[str, Any]:
    return {
        "concept_id": concept_id,
        "user_id": user_id,
        "lemma_jobs": lemma_jobs,
        "languages": languages,
        "gb_job_id": None,
        "gb_status": GB_STATUS_PENDING,
        "gb_lemma_id": None,
        "gb_explanation_language": None,
        "quota_logged": False,
        "charge_quota_on_success": charge_quota_on_success,
        "setup_complete": False,
        "setup_succeeded": False,
    }


async def _load_setup(redis: Any, concept_id: int) -> Optional[Dict[str, Any]]:
    if redis is not None:
        raw = await redis.get(card_setup_key(concept_id))
        if not raw:
            return None
        if isinstance(raw, bytes):
            raw = raw.decode("utf-8")
        return json.loads(raw)
    return _memory_setups.get(concept_id)


async def _save_setup(redis: Any, concept_id: int, data: Dict[str, Any]) -> None:
    _memory_setups[concept_id] = data
    if redis is not None:
        await redis.set(
            card_setup_key(concept_id),
            json.dumps(data),
            ex=CARD_SETUP_TTL,
        )


async def register_card_setup(
    redis: Any,
    *,
    concept_id: int,
    user_id: int,
    lemma_job_entries: List[Tuple[str, str]],
    charge_quota_on_success: bool,
) -> None:
    """Register tracked setup after lemma jobs are enqueued. lemma_job_entries: (job_id, lang)."""
    lemma_jobs = {lang.lower(): job_id for job_id, lang in lemma_job_entries}
    languages = list(lemma_jobs.keys())
    data = _new_setup(
        concept_id=concept_id,
        user_id=user_id,
        lemma_jobs=lemma_jobs,
        languages=languages,
        charge_quota_on_success=charge_quota_on_success,
    )
    await _save_setup(redis, concept_id, data)
    logger.info(
        "Registered card setup concept_id=%s languages=%s charge_quota=%s",
        concept_id,
        languages,
        charge_quota_on_success,
    )


def is_card_setup_active(concept_id: Optional[int]) -> bool:
    if concept_id is None:
        return False
    setup = _memory_setups.get(concept_id)
    if setup and not setup.get("setup_complete"):
        return True
    return False


async def is_card_setup_active_async(redis: Any, concept_id: int) -> bool:
    setup = await _load_setup(redis, concept_id)
    return setup is not None and not setup.get("setup_complete", True)


def _learning_lemma_for_breakdown(
    session: Session, concept_id: int, owner: User
) -> Optional[Tuple[int, str]]:
    """Return (lemma_id, native_explanation_code) or None if GB not applicable."""
    native = (owner.lang_native or "").strip().lower()
    if not native:
        return None

    lemmas = session.exec(
        select(Lemma).where(Lemma.concept_id == concept_id)
    ).all()
    if not lemmas:
        return None

    learning = (owner.lang_learning or "").strip().lower()

    def pick_lemma() -> Optional[Lemma]:
        if learning:
            for lem in lemmas:
                if lem.language_code.strip().lower() == learning:
                    return lem
        for lem in lemmas:
            if lem.language_code.strip().lower() != native:
                return lem
        return None

    lemma = pick_lemma()
    if lemma is None or lemma.id is None:
        return None
    if lemma.language_code.strip().lower() == native:
        return None
    return lemma.id, native


async def _lemma_status_for_lang(
    redis: Any, job_id: str
) -> str:
    st = await jq.get_job_status(redis, job_id)
    if not st:
        return "not_found"
    return str(st.get("status") or "pending")


async def _all_lemma_jobs_terminal(
    redis: Any, setup: Dict[str, Any]
) -> Tuple[bool, Dict[str, str]]:
    statuses: Dict[str, str] = {}
    for lang, job_id in setup.get("lemma_jobs", {}).items():
        statuses[lang] = await _lemma_status_for_lang(redis, job_id)
    all_terminal = all(s in LEMMA_TERMINAL for s in statuses.values())
    return all_terminal, statuses


def _lemmas_all_succeeded(statuses: Dict[str, str]) -> bool:
    return bool(statuses) and all(s == "completed" for s in statuses.values())


async def on_lemma_job_finished(
    redis: Any,
    concept_id: int,
    job_id: str,
) -> None:
    setup = await _load_setup(redis, concept_id)
    if not setup or setup.get("setup_complete"):
        return
    if job_id not in setup.get("lemma_jobs", {}).values():
        return

    all_terminal, statuses = await _all_lemma_jobs_terminal(redis, setup)
    if not all_terminal:
        return

    if not _lemmas_all_succeeded(statuses):
        await _finish_setup(redis, concept_id, setup, succeeded=False)
        return

    gb_status = setup.get("gb_status")
    if gb_status in (GB_STATUS_COMPLETED, GB_STATUS_SKIPPED, GB_STATUS_FAILED):
        await _try_complete_setup(redis, concept_id)
        return
    if gb_status == GB_STATUS_PROCESSING:
        return

    await _maybe_start_grammar_breakdown(redis, concept_id, setup)


async def _maybe_start_grammar_breakdown(
    redis: Any, concept_id: int, setup: Dict[str, Any]
) -> None:
    with Session(engine) as session:
        concept = session.get(Concept, concept_id)
        if not concept:
            setup["gb_status"] = GB_STATUS_SKIPPED
            await _save_setup(redis, concept_id, setup)
            await _try_complete_setup(redis, concept_id)
            return
        owner = session.get(User, setup["user_id"])
        if not owner:
            setup["gb_status"] = GB_STATUS_FAILED
            await _save_setup(redis, concept_id, setup)
            await _finish_setup(redis, concept_id, setup, succeeded=False)
            return

        picked = _learning_lemma_for_breakdown(session, concept_id, owner)
        if picked is None:
            setup["gb_status"] = GB_STATUS_SKIPPED
            await _save_setup(redis, concept_id, setup)
            await _try_complete_setup(redis, concept_id)
            return

        lemma_id, expl_lang = picked
        setup["gb_lemma_id"] = lemma_id
        setup["gb_explanation_language"] = expl_lang

        existing = get_existing_breakdown(session, lemma_id, expl_lang)
        if existing is not None:
            setup["gb_status"] = GB_STATUS_COMPLETED
            await _save_setup(redis, concept_id, setup)
            await _try_complete_setup(redis, concept_id)
            return

    setup["gb_status"] = GB_STATUS_PROCESSING
    await _save_setup(redis, concept_id, setup)

    if redis is not None:
        gb_job_id = await jq.enqueue_grammar_breakdown_job(
            redis,
            concept_id=concept_id,
            lemma_id=lemma_id,
            explanation_language_code=expl_lang,
        )
        if gb_job_id:
            setup["gb_job_id"] = gb_job_id
            await _save_setup(redis, concept_id, setup)
        else:
            await _run_grammar_breakdown_inline(redis, concept_id, lemma_id, expl_lang)
    else:
        await _run_grammar_breakdown_inline(redis, concept_id, lemma_id, expl_lang)


async def _run_grammar_breakdown_inline(
    redis: Any,
    concept_id: int,
    lemma_id: int,
    explanation_language_code: str,
) -> None:
    setup = await _load_setup(redis, concept_id)
    if not setup:
        return

    def _work() -> None:
        with Session(engine) as session:
            get_or_create_breakdown(
                session=session,
                lemma_id=lemma_id,
                explanation_language_code=explanation_language_code,
            )
            session.commit()

    try:
        await asyncio.to_thread(_work)
        setup["gb_status"] = GB_STATUS_COMPLETED
    except Exception as e:
        logger.warning(
            "Inline grammar breakdown failed concept_id=%s lemma_id=%s: %s",
            concept_id,
            lemma_id,
            e,
            exc_info=True,
        )
        setup["gb_status"] = GB_STATUS_FAILED
    await _save_setup(redis, concept_id, setup)
    await _try_complete_setup(redis, concept_id)


async def on_grammar_breakdown_job_finished(
    redis: Any,
    concept_id: int,
    *,
    succeeded: bool,
) -> None:
    setup = await _load_setup(redis, concept_id)
    if not setup or setup.get("setup_complete"):
        return
    setup["gb_status"] = GB_STATUS_COMPLETED if succeeded else GB_STATUS_FAILED
    await _save_setup(redis, concept_id, setup)
    await _try_complete_setup(redis, concept_id)


async def _try_complete_setup(redis: Any, concept_id: int) -> None:
    setup = await _load_setup(redis, concept_id)
    if not setup or setup.get("setup_complete"):
        return

    all_terminal, statuses = await _all_lemma_jobs_terminal(redis, setup)
    if not all_terminal or not _lemmas_all_succeeded(statuses):
        return

    gb_status = setup.get("gb_status")
    if gb_status not in (GB_STATUS_COMPLETED, GB_STATUS_SKIPPED):
        if gb_status == GB_STATUS_PROCESSING:
            gb_job_id = setup.get("gb_job_id")
            if gb_job_id and redis is not None:
                st = await jq.get_job_status(redis, gb_job_id)
                if st and st.get("status") == "completed":
                    setup["gb_status"] = GB_STATUS_COMPLETED
                    await _save_setup(redis, concept_id, setup)
                elif st and st.get("status") == "failed":
                    await _finish_setup(redis, concept_id, setup, succeeded=False)
                    return
                else:
                    return
            return
        if gb_status == GB_STATUS_FAILED:
            await _finish_setup(redis, concept_id, setup, succeeded=False)
            return
        return

    await _finish_setup(redis, concept_id, setup, succeeded=True)


async def _finish_setup(
    redis: Any,
    concept_id: int,
    setup: Dict[str, Any],
    *,
    succeeded: bool,
) -> None:
    if setup.get("setup_complete"):
        return
    setup["setup_complete"] = True
    setup["setup_succeeded"] = succeeded

    if succeeded and setup.get("charge_quota_on_success") and not setup.get("quota_logged"):
        user_id = setup["user_id"]
        try:
            with Session(engine) as session:
                user = session.get(User, user_id)
                if user and not getattr(user, "is_admin", False):
                    log_concept_creation_for_quota(session, user_id)
                    session.commit()
                    setup["quota_logged"] = True
                    logger.info("Card setup quota logged concept_id=%s user_id=%s", concept_id, user_id)
        except Exception as e:
            logger.exception("Failed to log card setup quota concept_id=%s: %s", concept_id, e)

    await _save_setup(redis, concept_id, setup)


async def build_setup_status(
    redis: Any,
    session: Session,
    concept_id: int,
) -> Optional[Dict[str, Any]]:
    setup = await _load_setup(redis, concept_id)
    if not setup:
        return None

    lemma_statuses: Dict[str, str] = {}
    for lang, job_id in setup.get("lemma_jobs", {}).items():
        lemma_statuses[lang] = await _lemma_status_for_lang(redis, job_id)

    gb_status = setup.get("gb_status", GB_STATUS_PENDING)
    gb_job_id = setup.get("gb_job_id")
    if gb_status == GB_STATUS_PROCESSING and gb_job_id and redis is not None:
        st = await jq.get_job_status(redis, gb_job_id)
        if st:
            js = st.get("status")
            if js == "completed":
                gb_status = GB_STATUS_COMPLETED
                setup["gb_status"] = GB_STATUS_COMPLETED
                await _save_setup(redis, concept_id, setup)
                await _try_complete_setup(redis, concept_id)
                setup = await _load_setup(redis, concept_id) or setup
            elif js == "failed":
                gb_status = GB_STATUS_FAILED

    if gb_status == GB_STATUS_PENDING:
        all_terminal = all(s in LEMMA_TERMINAL for s in lemma_statuses.values())
        if all_terminal and _lemmas_all_succeeded(lemma_statuses):
            gb_lemma_id = setup.get("gb_lemma_id")
            expl = setup.get("gb_explanation_language")
            if gb_lemma_id and expl:
                existing = get_existing_breakdown(session, gb_lemma_id, expl)
                if existing is not None:
                    gb_status = GB_STATUS_COMPLETED

    setup_complete = bool(setup.get("setup_complete"))
    setup_succeeded = bool(setup.get("setup_succeeded"))

    if not setup_complete:
        lemmas_done = all(s in LEMMA_TERMINAL for s in lemma_statuses.values())
        if lemmas_done and not _lemmas_all_succeeded(lemma_statuses):
            setup_complete = True
            setup_succeeded = False
        elif lemmas_done and gb_status in (
            GB_STATUS_COMPLETED,
            GB_STATUS_SKIPPED,
            GB_STATUS_FAILED,
        ):
            setup_complete = True
            setup_succeeded = _lemmas_all_succeeded(lemma_statuses) and gb_status in (
                GB_STATUS_COMPLETED,
                GB_STATUS_SKIPPED,
            )

    return {
        "concept_id": concept_id,
        "lemmas": lemma_statuses,
        "grammar_breakdown": gb_status,
        "setup_complete": setup_complete,
        "setup_succeeded": setup_succeeded,
        "quota_consumed": bool(setup.get("quota_logged")),
    }


def check_can_start_setup(
    session: Session,
    user: User,
    *,
    additional_slots: int = 1,
) -> None:
    """Raise HTTPException-compatible check: caller should enforce 403 if over limit."""
    from fastapi import HTTPException, status
    from app.core.config import ADMIN_EFFECTIVE_DAILY_QUOTA

    if getattr(user, "is_admin", False):
        return
    created_today = get_daily_concept_creation_count(
        session, user.id, timezone_str=user.timezone
    )
    limit = get_daily_concept_limit(is_user_subscriber(session, user.id))
    if created_today + additional_slots > limit:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"Daily limit reached ({limit} cards per day). Resets at midnight in your timezone.",
        )
