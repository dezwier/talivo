"""Canonical CEFR vocab topic names and concept.cefr alignment."""

from __future__ import annotations

import logging
import re
from typing import Iterable, Optional

from sqlalchemy import func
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
# A pack of 100 cards within a band, e.g. ``A1.3 Vocab``: the decks learners pick and buy.
_PACK_NAME_RE = re.compile(
    r"^(A1|A2|B1|B2|C1|C2)\.(\d+)\s+Vocab$",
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
    """Return the CEFR band if ``name`` is a band, pack or legacy POS vocab topic."""
    if not name or not name.strip():
        return None
    trimmed = name.strip()
    canonical = _CANONICAL_NAME_RE.match(trimmed) or _PACK_NAME_RE.match(trimmed)
    if canonical:
        return canonical.group(1).upper()
    legacy = _LEGACY_POS_NAME_RE.match(trimmed)
    if legacy:
        return legacy.group(1).upper()
    return None


def pack_number(name: Optional[str]) -> Optional[int]:
    """The pack number of a pack deck name (``A1.3 Vocab`` -> 3), else None."""
    match = _PACK_NAME_RE.match((name or "").strip())
    return int(match.group(2)) if match else None


def is_level_deck(topic: Topic) -> bool:
    """A public words deck with a level name. A user's own deck is never one, whatever its name."""
    return (
        topic.visibility == TopicVisibility.PUBLIC
        and topic.word_type == TopicWordType.WORDS
        and parse_cefr_vocab_topic_name(topic.name) is not None
    )


def level_deck_ids(session: Session, topic_ids: Iterable[int]) -> set[int]:
    """Which of ``topic_ids`` are level decks."""
    topics = session.exec(select(Topic).where(Topic.id.in_(list(topic_ids)))).all()
    return {int(topic.id) for topic in topics if is_level_deck(topic)}


def find_cefr_vocab_topic(session: Session, band: str) -> Optional[Topic]:
    """The public words deck a card of ``band`` goes to: ``{band} Vocab``, or once the band
    is split into packs, its last pack (``{band}.N Vocab`` with the highest N)."""
    normalized = normalize_cefr_band(band)
    if not normalized:
        return None
    wanted = cefr_vocab_topic_name(normalized).lower()
    topics = session.exec(
        select(Topic).where(Topic.visibility == TopicVisibility.PUBLIC)
    ).all()
    words = [topic for topic in topics if topic.word_type == TopicWordType.WORDS]
    matches = [topic for topic in words if (topic.name or "").strip().lower() == wanted]
    if matches:
        matches.sort(key=lambda topic: int(topic.id or 0))
        return matches[0]
    packs = [
        topic
        for topic in words
        if pack_number(topic.name) is not None and parse_cefr_vocab_topic_name(topic.name) == normalized
    ]
    if not packs:
        return None
    packs.sort(key=lambda topic: (pack_number(topic.name) or 0, int(topic.id or 0)))
    return packs[-1]


def _cefr_topic_ids_by_band(session: Session) -> dict[int, str]:
    """The band of every level deck, by deck id."""
    return {
        int(topic.id): parse_cefr_vocab_topic_name(topic.name)
        for topic in session.exec(select(Topic)).all()
        if topic.id is not None and is_level_deck(topic)
    }


def keep_stored_packs(session: Session, stored_topic_ids: set[int], sent_topic_ids: set[int]) -> set[int]:
    """The decks a card save asks for, with its vocab packs as stored.

    The dictionary shows a card in the pack its learning language puts it in (pack_view.py), and
    a save sends that pack back. So a sent pack of a level the card is already in says "still in
    this level", not "move it": the stored pack of that level stays and the sent one is dropped.
    A level the save does not name is left (the card leaves its pack), and a pack of a level the
    card is not in is a new pack, as before."""
    band_by_topic_id = _cefr_topic_ids_by_band(session)
    stored_bands = {band_by_topic_id[topic_id] for topic_id in stored_topic_ids if topic_id in band_by_topic_id}
    sent_bands = {band_by_topic_id[topic_id] for topic_id in sent_topic_ids if topic_id in band_by_topic_id}
    same_level = stored_bands & sent_bands
    kept = {topic_id for topic_id in sent_topic_ids if band_by_topic_id.get(topic_id) not in same_level}
    return kept | {topic_id for topic_id in stored_topic_ids if band_by_topic_id.get(topic_id) in same_level}


def _on_sentences_topic(session: Session, topic_ids: list[int]) -> bool:
    if not topic_ids:
        return False
    return session.exec(
        select(Topic.id).where(Topic.id.in_(topic_ids), Topic.word_type == TopicWordType.SENTENCES).limit(1)
    ).first() is not None


def align_concept_cefr_and_topics(
    session: Session,
    concept: Concept,
    *,
    cefr_is_authoritative: bool,
) -> None:
    """Keep ``concept.cefr`` and CEFR vocab topic membership in lockstep.

    When ``cefr_is_authoritative`` is True (admin lexicon update), ``concept.cefr``
    decides which CEFR vocab topic to keep. Otherwise current CEFR vocab topic
    links decide ``concept.cefr``.
    """
    if concept.id is None:
        session.flush()
    assert concept.id is not None

    band_by_topic_id = _cefr_topic_ids_by_band(session)
    links = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
    ).all()
    cefr_links = [link for link in links if link.topic_id in band_by_topic_id]

    # A level is for words. A sentence (a card without a word type, of a sentences pack, in no
    # vocab pack) has none, whoever asks: it is not put in a vocab pack either. A private deck
    # is a sentences pack by default, so a card with a word type there is still a word.
    is_word = bool((concept.word_type or "").strip())
    if not cefr_links and not is_word and _on_sentences_topic(session, [link.topic_id for link in links]):
        concept.cefr = None
        return

    if cefr_is_authoritative:
        desired_band = normalize_cefr_band(concept.cefr)
        concept.cefr = desired_band
        desired_topic_id: Optional[int] = None
        already_there = [
            link for link in cefr_links if desired_band and band_by_topic_id[link.topic_id] == desired_band
        ]
        if already_there:
            # Already in a deck (or pack) of this band: stay in that pack.
            desired_topic_id = int(already_there[-1].topic_id)
        elif desired_band:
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
        # A new card joins the end of the pack.
        last = session.exec(
            select(func.max(ConceptTopic.position)).where(ConceptTopic.topic_id == keep_topic_id)
        ).one()
        session.add(
            ConceptTopic(concept_id=concept_id, topic_id=keep_topic_id, position=int(last or 0) + 1)
        )
