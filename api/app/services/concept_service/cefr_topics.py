"""Canonical CEFR vocab topic names and concept.cefr alignment."""

from __future__ import annotations

import logging
import re
from typing import Optional

from sqlmodel import Session, select

from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.topic import Topic

logger = logging.getLogger(__name__)

CEFR_BANDS: tuple[str, ...] = ("A1", "A2", "B1", "B2", "C1", "C2")
_CEFR_BAND_SET = frozenset(CEFR_BANDS)

_CANONICAL_NAME_RE = re.compile(
    r"^(A1|A2|B1|B2|C1|C2)\s+Vocab$",
    re.IGNORECASE,
)
_LEGACY_POS_NAME_RE = re.compile(
    r"^Vocab\s+(A1|A2|B1|B2|C1|C2)\s+-",
    re.IGNORECASE,
)


def cefr_vocab_topic_name(band: str) -> str:
    """Public topic name for a CEFR band, e.g. ``A1 Vocab``."""
    return f"{normalize_cefr_band(band)} Vocab"


def normalize_cefr_band(value: Optional[str]) -> Optional[str]:
    if value is None:
        return None
    band = value.strip().upper()
    if band not in _CEFR_BAND_SET:
        return None
    return band


def parse_cefr_vocab_topic_name(name: Optional[str]) -> Optional[str]:
    """Return the CEFR band if ``name`` is a canonical or legacy POS vocab topic."""
    if not name or not name.strip():
        return None
    trimmed = name.strip()
    canonical = _CANONICAL_NAME_RE.match(trimmed)
    if canonical:
        return canonical.group(1).upper()
    legacy = _LEGACY_POS_NAME_RE.match(trimmed)
    if legacy:
        return legacy.group(1).upper()
    return None


def find_cefr_vocab_topic(session: Session, band: str) -> Optional[Topic]:
    """Public words topic named ``{band} Vocab`` (case-insensitive)."""
    normalized = normalize_cefr_band(band)
    if not normalized:
        return None
    wanted = cefr_vocab_topic_name(normalized).lower()
    topics = session.exec(
        select(Topic).where(Topic.visibility == TopicVisibility.PUBLIC)
    ).all()
    matches = [
        topic
        for topic in topics
        if (topic.name or "").strip().lower() == wanted
        and topic.word_type == TopicWordType.WORDS
    ]
    if not matches:
        return None
    matches.sort(key=lambda topic: int(topic.id or 0))
    return matches[0]


def _cefr_topic_ids_by_band(session: Session) -> dict[int, str]:
    """Public WORDS decks whose names are canonical/legacy CEFR vocab topics.

    Private decks often reuse the old ``Vocab A1 - …`` naming. Treating those
    as official CEFR topics made create/update drop extra memberships.
    """
    topics = session.exec(
        select(Topic).where(
            Topic.visibility == TopicVisibility.PUBLIC,
            Topic.word_type == TopicWordType.WORDS,
        )
    ).all()
    mapping: dict[int, str] = {}
    for topic in topics:
        if topic.id is None:
            continue
        band = parse_cefr_vocab_topic_name(topic.name)
        if band:
            mapping[int(topic.id)] = band
    return mapping


def align_concept_cefr_and_topics(
    session: Session,
    concept: Concept,
    *,
    cefr_is_authoritative: bool,
) -> None:
    """Keep ``concept.cefr`` and CEFR vocab topic membership in lockstep.

    When ``cefr_is_authoritative`` is True (admin lexicon update), ``concept.cefr``
    decides which public CEFR vocab topic to keep. Otherwise current public CEFR
    vocab topic links decide ``concept.cefr``. Private decks that reuse the
    ``Vocab A1 - …`` naming are not CEFR vocab topics.
    """
    if concept.id is None:
        session.flush()
    assert concept.id is not None

    band_by_topic_id = _cefr_topic_ids_by_band(session)
    links = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
    ).all()
    cefr_links = [link for link in links if link.topic_id in band_by_topic_id]

    if cefr_is_authoritative:
        desired_band = normalize_cefr_band(concept.cefr)
        concept.cefr = desired_band
        desired_topic_id: Optional[int] = None
        if desired_band:
            topic = find_cefr_vocab_topic(session, desired_band)
            if topic is None or topic.id is None:
                logger.warning(
                    "CEFR vocab topic %s not found; leaving concept %s unlinked",
                    cefr_vocab_topic_name(desired_band),
                    concept.id,
                )
            else:
                desired_topic_id = int(topic.id)
        _replace_cefr_links(
            session,
            concept_id=int(concept.id),
            keep_topic_id=desired_topic_id,
            existing_cefr_links=cefr_links,
        )
        return

    if not cefr_links:
        concept.cefr = None
        return

    # Last assigned CEFR vocab topic wins if several are present.
    keep_link = cefr_links[-1]
    keep_band = band_by_topic_id[keep_link.topic_id]
    concept.cefr = keep_band
    _replace_cefr_links(
        session,
        concept_id=int(concept.id),
        keep_topic_id=int(keep_link.topic_id),
        existing_cefr_links=cefr_links,
    )


def _replace_cefr_links(
    session: Session,
    *,
    concept_id: int,
    keep_topic_id: Optional[int],
    existing_cefr_links: list[ConceptTopic],
) -> None:
    keep_ids = {keep_topic_id} if keep_topic_id is not None else set()
    for link in existing_cefr_links:
        if link.topic_id not in keep_ids:
            session.delete(link)
    existing_ids = {link.topic_id for link in existing_cefr_links}
    if keep_topic_id is not None and keep_topic_id not in existing_ids:
        session.add(ConceptTopic(concept_id=concept_id, topic_id=keep_topic_id))
