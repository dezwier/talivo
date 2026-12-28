"""Is a new card a word or a sentence? Asked once per card, before its first lemma is made.

A card made in the app has no part of speech, so its lemma prompt could not tell a word from a
sentence. The verdict gives a word its part of speech (as a level word has one), and when it is
not the kind the card was made as, leaves a suggestion for the user to answer
(``kind_move_service``). The card is never moved here.
"""
from __future__ import annotations

import logging
from contextlib import contextmanager
from typing import Iterator, Optional

from lfd_llm import LLMError
from sqlalchemy import text
from sqlmodel import Session, select

from app.llm_config import load_config
from app.models.concept import Concept
from app.models.enums import CardKind
from app.services.lemma_service.service import ALLOWED_POS_ENGLISH
from app.services.llm_service import CARD_REASONING, call_llm_json

logger = logging.getLogger(__name__)

_CLASSIFY = load_config("classify")

# The card's other languages wait for this call, so it gets less time than a lemma.
_TIMEOUT_S = 60
_MAX_OUTPUT_TOKENS = 2000
# First key of the advisory lock, the concept id being the second.
_LOCK_NAMESPACE = 7_201


def classify_instructions() -> str:
    """The prompt without the card."""
    answer = _CLASSIFY["answer"].format(pos=" | ".join(sorted(ALLOWED_POS_ENGLISH)))
    return f"{_CLASSIFY['role']}\n\nRules:\n{_CLASSIFY['rules']}\n\n{answer}"


def build_classify_prompt(term: str, description: Optional[str]) -> str:
    card = f"Description: {description}\n\nText: {term}" if description else f"Text: {term}"
    return f"{classify_instructions()}\n\n---\n\n{card}"


def classify_card_text(term: str, description: Optional[str]) -> Optional[str]:
    """The English part of speech of a word, None for a sentence. Raises ValueError on an
    unusable answer, and whatever the call raises when there is none."""
    try:
        answer, _usage = call_llm_json(
            build_classify_prompt(term, description),
            feature="card_classify",
            max_output_tokens=_MAX_OUTPUT_TOKENS,
            reasoning=CARD_REASONING,
            timeout_s=_TIMEOUT_S,
        )
    except LLMError as error:
        if isinstance(error.__cause__, ValueError):  # it answered, but not in JSON
            raise ValueError(str(error)) from error
        raise
    kind = answer.get("kind") if isinstance(answer, dict) else None
    if kind == "sentence":
        return None
    if kind != "word":
        raise ValueError(f"kind must be word or sentence, not {kind!r}")
    pos = answer.get("pos")
    label = pos.strip().lower() if isinstance(pos, str) else None
    if label not in ALLOWED_POS_ENGLISH:
        raise ValueError(f"pos must be an English part of speech, not {pos!r}")
    return label


def ensure_card_classified(session: Session, concept_id: int) -> None:
    """Classify the card if it still has to be. Never raises: when it fails, the card is made as
    a sentence, without a question. After an unusable answer it is not classified again; when the
    model or the database failed, the next job of the card tries again.

    For a card to classify, commits ``session`` (also before the call, so that no transaction is
    open while the model answers): objects loaded from it are expired.
    """
    try:
        _classify_if_needed(session, concept_id)
    except Exception:
        logger.warning("Could not classify concept %s now; its next job will", concept_id, exc_info=True)
        session.rollback()


def _classify_if_needed(session: Session, concept_id: int) -> None:
    if not _needs_classification(session, concept_id):
        return
    session.commit()
    with _classification_lock(session, concept_id):
        # Another language's job may have done it while this one waited.
        card = session.exec(
            select(Concept.term, Concept.description, Concept.word_type)
            .where(Concept.id == concept_id, Concept.needs_classification)
        ).first()
        session.commit()
        if card is None:
            return
        term, description, word_type = card
        pos, usable = None, False
        if not _has_text(word_type):
            try:
                pos = classify_card_text(term, description)
                usable = True
            except ValueError:
                logger.warning("No usable verdict on concept %s; it stays a sentence", concept_id, exc_info=True)
        _store(session, concept_id, pos, usable=usable)


def _store(session: Session, concept_id: int, pos: Optional[str], *, usable: bool) -> None:
    """Write the verdict on the card as it is now: it may have been moved, edited or deleted
    since. A part of speech an admin gave it stands, and leaves nothing to ask."""
    concept = session.get(Concept, concept_id, with_for_update=True, populate_existing=True)
    if concept is None:
        session.commit()
        return
    concept.needs_classification = False
    if usable and not _has_text(concept.word_type):
        verdict = CardKind.WORDS if pos else CardKind.SENTENCES
        concept.word_type = pos
        concept.kind_suggestion = verdict.value if concept.kind != verdict else None
    session.add(concept)
    session.commit()


def _needs_classification(session: Session, concept_id: int) -> bool:
    return bool(session.exec(select(Concept.needs_classification).where(Concept.id == concept_id)).first())


def _has_text(value: Optional[str]) -> bool:
    return bool((value or "").strip())


@contextmanager
def _classification_lock(session: Session, concept_id: int) -> Iterator[None]:
    """One classification of a card at a time, across processes; the others wait (Postgres only).
    A session lock on a connection of its own, so that no transaction is open during the call."""
    bind = session.get_bind()
    if bind.dialect.name != "postgresql":
        yield
        return
    key = {"namespace": _LOCK_NAMESPACE, "id": concept_id}
    with bind.connect() as connection:
        connection.execute(text("SELECT pg_advisory_lock(:namespace, :id)"), key)
        connection.commit()
        try:
            yield
        finally:
            try:
                connection.execute(text("SELECT pg_advisory_unlock(:namespace, :id)"), key)
                connection.commit()
            except Exception:
                # The verdict is stored by now. Ending the connection releases the lock, if a lost
                # connection has not done so already.
                logger.warning("Could not unlock the classification of concept %s", concept_id, exc_info=True)
                connection.invalidate()
