"""
Orchestrates post-create card setup: lemma jobs per language + grammar breakdown.

Tracks progress in the card_setup_state table (one row per concept, kept a day), so the API
and the worker see the same setup. Consumes one daily card quota only when all required steps
succeed.
"""
from __future__ import annotations

import logging
from datetime import datetime, timedelta
from typing import Any, Dict, Iterable, List, Optional, Tuple

from sqlalchemy import update
from sqlmodel import Session, select

from app.core.database import engine
from app.core.exceptions import AuthorizationError
from app.models.card_setup_state import CardSetupState
from app.models.concept import Concept
from app.models.models import Lemma, User
from app.services import job_queue as jq
from app.services.concept_service import (
    get_daily_concept_creation_count,
    get_daily_concept_limit,
    log_concept_creation_for_quota,
)
from app.services.grammar_breakdown_service.service import get_existing_breakdown
from app.services.subscription_service import is_user_subscriber

logger = logging.getLogger(__name__)

# A finished (or abandoned) setup's row is kept this long, for status polls.
SETUP_KEEP = timedelta(days=1)
# A running setup holds one unit of its user's daily quota this long (a job's lease), and a
# card just created holds one until its setup is registered.
RESERVED_SETUP = timedelta(minutes=15)
RESERVED_NEW_CARD = timedelta(minutes=2)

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


def _load_setup_sync(concept_id: int) -> Optional[Dict[str, Any]]:
    with Session(engine) as session:
        row = session.get(CardSetupState, concept_id)
        if row is None or row.updated_at < datetime.utcnow() - SETUP_KEEP:
            return None
        return dict(row.data)


async def _load_setup(concept_id: int) -> Optional[Dict[str, Any]]:
    return _load_setup_sync(concept_id)


async def _save_setup(concept_id: int, data: Dict[str, Any]) -> None:
    with Session(engine) as session:
        session.merge(CardSetupState(concept_id=concept_id, data=dict(data), updated_at=datetime.utcnow()))
        session.commit()


async def register_card_setup(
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
    await _save_setup(concept_id, data)
    with Session(engine) as session:
        old = session.exec(
            select(CardSetupState).where(CardSetupState.updated_at < datetime.utcnow() - SETUP_KEEP)
        ).all()
        for row in old:
            session.delete(row)
        session.commit()
    logger.info(
        "Registered card setup concept_id=%s languages=%s charge_quota=%s",
        concept_id,
        languages,
        charge_quota_on_success,
    )


def is_card_setup_active(concept_id: Optional[int]) -> bool:
    if concept_id is None:
        return False
    setup = _load_setup_sync(concept_id)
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
    job_id: str
) -> str:
    st = await jq.get_job_status(job_id)
    if not st:
        return "not_found"
    return str(st.get("status") or "pending")


async def _all_lemma_jobs_terminal(
    setup: Dict[str, Any]
) -> Tuple[bool, Dict[str, str]]:
    statuses: Dict[str, str] = {}
    for lang, job_id in setup.get("lemma_jobs", {}).items():
        statuses[lang] = await _lemma_status_for_lang(job_id)
    all_terminal = all(s in LEMMA_TERMINAL for s in statuses.values())
    return all_terminal, statuses


def _lemmas_all_succeeded(statuses: Dict[str, str]) -> bool:
    return bool(statuses) and all(s == "completed" for s in statuses.values())


async def on_lemma_job_finished(
    concept_id: int,
    job_id: str,
) -> None:
    setup = await _load_setup(concept_id)
    if not setup or setup.get("setup_complete"):
        return
    if job_id not in setup.get("lemma_jobs", {}).values():
        return

    all_terminal, statuses = await _all_lemma_jobs_terminal(setup)
    if not all_terminal:
        return

    _end_classification(concept_id)
    if not _lemmas_all_succeeded(statuses):
        await _finish_setup(concept_id, setup, succeeded=False)
        return

    gb_status = setup.get("gb_status")
    if gb_status in (GB_STATUS_COMPLETED, GB_STATUS_SKIPPED, GB_STATUS_FAILED):
        await _try_complete_setup(concept_id)
        return
    if gb_status == GB_STATUS_PROCESSING:
        return

    await _maybe_start_grammar_breakdown(concept_id, setup)


def _end_classification(concept_id: int) -> None:
    """The card is made. If the model never said whether it is a word or a sentence, it stays as
    it is: a language added later must not change its format or raise the question."""
    with Session(engine) as session:
        session.execute(
            update(Concept)
            .where(Concept.id == concept_id, Concept.needs_classification)
            .values(needs_classification=False)
        )
        session.commit()


async def _maybe_start_grammar_breakdown(
    concept_id: int, setup: Dict[str, Any]
) -> None:
    with Session(engine) as session:
        concept = session.get(Concept, concept_id)
        if not concept:
            setup["gb_status"] = GB_STATUS_SKIPPED
            await _save_setup(concept_id, setup)
            await _try_complete_setup(concept_id)
            return
        owner = session.get(User, setup["user_id"])
        if not owner:
            setup["gb_status"] = GB_STATUS_FAILED
            await _save_setup(concept_id, setup)
            await _finish_setup(concept_id, setup, succeeded=False)
            return

        picked = _learning_lemma_for_breakdown(session, concept_id, owner)
        if picked is None:
            setup["gb_status"] = GB_STATUS_SKIPPED
            await _save_setup(concept_id, setup)
            await _try_complete_setup(concept_id)
            return

        lemma_id, expl_lang = picked
        setup["gb_lemma_id"] = lemma_id
        setup["gb_explanation_language"] = expl_lang

        existing = get_existing_breakdown(session, lemma_id, expl_lang)
        if existing is not None:
            setup["gb_status"] = GB_STATUS_COMPLETED
            await _save_setup(concept_id, setup)
            await _try_complete_setup(concept_id)
            return

    setup["gb_status"] = GB_STATUS_PROCESSING
    await _save_setup(concept_id, setup)

    setup["gb_job_id"] = await jq.enqueue_grammar_breakdown_job(
        concept_id=concept_id,
        lemma_id=lemma_id,
        explanation_language_code=expl_lang,
    )
    await _save_setup(concept_id, setup)


async def on_grammar_breakdown_job_finished(
    concept_id: int,
    *,
    succeeded: bool,
) -> None:
    setup = await _load_setup(concept_id)
    if not setup or setup.get("setup_complete"):
        return
    setup["gb_status"] = GB_STATUS_COMPLETED if succeeded else GB_STATUS_FAILED
    await _save_setup(concept_id, setup)
    await _try_complete_setup(concept_id)


async def _try_complete_setup(concept_id: int) -> None:
    setup = await _load_setup(concept_id)
    if not setup or setup.get("setup_complete"):
        return

    all_terminal, statuses = await _all_lemma_jobs_terminal(setup)
    if not all_terminal or not _lemmas_all_succeeded(statuses):
        return

    gb_status = setup.get("gb_status")
    if gb_status not in (GB_STATUS_COMPLETED, GB_STATUS_SKIPPED):
        if gb_status == GB_STATUS_PROCESSING:
            gb_job_id = setup.get("gb_job_id")
            if gb_job_id:
                st = await jq.get_job_status(gb_job_id)
                if st and st.get("status") == "completed":
                    setup["gb_status"] = GB_STATUS_COMPLETED
                    await _save_setup(concept_id, setup)
                elif st and st.get("status") == "failed":
                    await _finish_setup(concept_id, setup, succeeded=False)
                    return
                else:
                    return
            return
        if gb_status == GB_STATUS_FAILED:
            await _finish_setup(concept_id, setup, succeeded=False)
            return
        return

    await _finish_setup(concept_id, setup, succeeded=True)


async def _finish_setup(
    concept_id: int,
    setup: Dict[str, Any],
    *,
    succeeded: bool,
) -> None:
    """Marks the setup finished, once. The row is locked, so when two workers finish the last
    jobs together only the first marks it, and the quota is charged in that same transaction."""
    with Session(engine) as session:
        row = session.exec(
            select(CardSetupState).where(CardSetupState.concept_id == concept_id).with_for_update()
        ).first()
        if row is None or row.data.get("setup_complete"):
            return
        data = {**setup, "setup_complete": True, "setup_succeeded": succeeded}
        if succeeded and data.get("charge_quota_on_success") and not data.get("quota_logged"):
            user = session.get(User, data["user_id"])
            if user is not None and not user.is_admin:
                log_concept_creation_for_quota(session, user.id)
                data["quota_logged"] = True
        row.data = data
        row.updated_at = datetime.utcnow()
        session.add(row)
        session.commit()
    setup.update(data)
    if data.get("quota_logged"):
        logger.info("Card setup quota logged concept_id=%s user_id=%s", concept_id, data["user_id"])


async def build_setup_status(
    session: Session,
    concept_id: int,
) -> Optional[Dict[str, Any]]:
    setup = await _load_setup(concept_id)
    if not setup:
        return None

    lemma_statuses: Dict[str, str] = {}
    for lang, job_id in setup.get("lemma_jobs", {}).items():
        lemma_statuses[lang] = await _lemma_status_for_lang(job_id)

    gb_status = setup.get("gb_status", GB_STATUS_PENDING)
    gb_job_id = setup.get("gb_job_id")
    if gb_status == GB_STATUS_PROCESSING and gb_job_id:
        st = await jq.get_job_status(gb_job_id)
        if st:
            js = st.get("status")
            if js == "completed":
                gb_status = GB_STATUS_COMPLETED
                setup["gb_status"] = GB_STATUS_COMPLETED
                await _save_setup(concept_id, setup)
                await _try_complete_setup(concept_id)
                setup = await _load_setup(concept_id) or setup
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


def reserved_units(
    session: Session, user_id: int, *, exclude_concept_ids: Iterable[int] = ()
) -> int:
    """Cards of this user whose generation is under way and not counted yet.

    A setup is only charged when it succeeds, so until then it holds its unit here; otherwise
    any number of cards could be started while the day's count still read zero. Counted: cards
    with a running setup, and cards created a moment ago that have no lemma yet (their setup
    is about to be registered). Both stop counting after a while, so a setup that never
    finishes does not block the user.
    """
    now = datetime.utcnow()
    held: set[int] = set()
    for row in session.exec(
        select(CardSetupState).where(CardSetupState.updated_at >= now - RESERVED_SETUP)
    ).all():
        if row.data.get("user_id") == user_id and not row.data.get("setup_complete"):
            held.add(int(row.concept_id))
    has_lemma = select(Lemma.id).where(Lemma.concept_id == Concept.id).exists()
    held.update(
        int(concept_id)
        for concept_id in session.exec(
            select(Concept.id).where(
                Concept.user_id == user_id,
                Concept.created_at >= now - RESERVED_NEW_CARD,
                ~has_lemma,
            )
        ).all()
    )
    return len(held - {int(concept_id) for concept_id in exclude_concept_ids})


def check_can_start_setup(
    session: Session,
    user: User,
    *,
    additional_slots: int = 1,
    concept_ids: Iterable[int] = (),
) -> None:
    """Raise AuthorizationError (surfaced as 403) when the daily card limit is reached.

    Counts what was charged today, what is under way ([reserved_units]) and the
    ``additional_slots`` asked for. ``concept_ids``: the cards those slots are for, so a card
    already under way is not counted twice.
    """

    if getattr(user, "is_admin", False):
        return
    created_today = get_daily_concept_creation_count(
        session, user.id, timezone_str=user.timezone
    )
    under_way = reserved_units(session, user.id, exclude_concept_ids=concept_ids)
    limit = get_daily_concept_limit(is_user_subscriber(session, user.id))
    if created_today + under_way + additional_slots > limit:
        raise AuthorizationError(f"Daily limit reached ({limit} cards per day). Resets at midnight in your timezone.")
