"""
Background prefill of grammar_breakdown for a lemma after card (lemma) creation.
Uses the same get_or_create_breakdown path as the API and cron; does not consume daily quota.
"""
import logging
import threading
from typing import FrozenSet

from sqlmodel import Session

from app.core.database import engine
from app.models.concept import Concept
from app.models.models import Lemma, User
from app.services.grammar_breakdown_service import get_or_create_breakdown

logger = logging.getLogger(__name__)


def _explanation_codes_for_owner(user: User) -> FrozenSet[str]:
    codes: set[str] = set()
    for raw in (user.lang_native, user.lang_learning):
        c = (raw or "").strip().lower()
        if c:
            codes.add(c)
    return frozenset(codes)


def prefill_grammar_breakdowns_for_lemma_owner(lemma_id: int) -> None:
    """
    Generate cached grammar breakdown rows for the concept owner's native and learning
    explanation languages (deduplicated). Failures are logged; does not raise.
    """
    with Session(engine) as session:
        lemma = session.get(Lemma, lemma_id)
        if not lemma:
            logger.warning("grammar_breakdown prefill: lemma_id=%s not found", lemma_id)
            return
        concept = session.get(Concept, lemma.concept_id)
        if not concept:
            logger.warning(
                "grammar_breakdown prefill: concept_id=%s not found for lemma_id=%s",
                lemma.concept_id,
                lemma_id,
            )
            return
        owner = session.get(User, concept.user_id)
        if not owner:
            logger.warning(
                "grammar_breakdown prefill: user_id=%s not found for lemma_id=%s",
                concept.user_id,
                lemma_id,
            )
            return

        codes = _explanation_codes_for_owner(owner)
        if not codes:
            logger.info(
                "grammar_breakdown prefill: no explanation languages for owner user_id=%s lemma_id=%s",
                owner.id,
                lemma_id,
            )
            return

        for code in sorted(codes):
            try:
                get_or_create_breakdown(
                    session=session,
                    lemma_id=lemma_id,
                    explanation_language_code=code,
                )
                session.commit()
            except Exception as e:
                session.rollback()
                logger.warning(
                    "grammar_breakdown prefill failed lemma_id=%s explanation_lang=%s: %s",
                    lemma_id,
                    code,
                    e,
                    exc_info=True,
                )


def schedule_grammar_breakdown_prefill(lemma_id: int | None) -> None:
    """Run prefill in a daemon thread so lemma jobs complete without waiting on Gemini."""
    if lemma_id is None or lemma_id <= 0:
        return

    def _run() -> None:
        try:
            prefill_grammar_breakdowns_for_lemma_owner(lemma_id)
        except Exception as e:
            logger.warning(
                "grammar_breakdown prefill thread failed lemma_id=%s: %s",
                lemma_id,
                e,
                exc_info=True,
            )

    thread = threading.Thread(target=_run, name=f"gb-prefill-{lemma_id}", daemon=True)
    thread.start()
