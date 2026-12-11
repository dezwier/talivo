"""
Background prefill of grammar_breakdown for a lemma after card (lemma) creation.
Uses the same get_or_create_breakdown path as the API and cron; does not consume daily quota.

Explanations are always in the owner's **native** language; the lemma text is analysed in its
own (typically learning) language. We do not prefill a second row keyed by lang_learning — that
would store explanations in the learning language and confuse dictionary/lesson payloads, which
only attach the native-explanation cache.
"""
import logging
import threading

from sqlmodel import Session

from app.core.database import engine
from app.models.concept import Concept
from app.models.models import Lemma, User
from app.services.ai_model_service import current_model
from app.services.grammar_breakdown_service.service import get_or_create_breakdown

logger = logging.getLogger(__name__)


def _native_explanation_code_for_prefill(user: User) -> str | None:
    c = (user.lang_native or "").strip().lower()
    return c or None


def prefill_grammar_breakdowns_for_lemma_owner(lemma_id: int) -> None:
    """
    Generate a cached grammar_breakdown row for (lemma, owner's native explanation language)
    when phrase language differs from native. Failures are logged; does not raise.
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

        code = _native_explanation_code_for_prefill(owner)
        if not code:
            logger.info(
                "grammar_breakdown prefill: no native language for owner user_id=%s lemma_id=%s",
                owner.id,
                lemma_id,
            )
            return

        if lemma.language_code.strip().lower() == code:
            logger.info(
                "grammar_breakdown prefill skip: lemma language equals native "
                "(cannot mix phrase and explanation) lemma_id=%s lang=%s",
                lemma_id,
                code,
            )
            return

        try:
            get_or_create_breakdown(
                session=session,
                lemma_id=lemma_id,
                explanation_language_code=code,
                order=[current_model("text")],  # the current model's version (others stay)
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
    """Run prefill in a daemon thread so lemma jobs complete without waiting on the LLM."""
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
