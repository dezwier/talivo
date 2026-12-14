"""The order of vocab pack cards: level, pack number, then the card's position in its pack.

One key per card (``pack_rank * 1000 + position``), lowest first. Lessons, the dictionary and
exports follow it. Cards with no place in a pack (sentences, user decks) have no key: they come
after the packs, by their date (the photo's) old to new, the undated last.
"""

from __future__ import annotations

from typing import Iterable, Optional

from sqlalchemy import case, func
from sqlmodel import Session, select

from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.topic import Topic
from app.services.concept_service.cefr_topics import (
    CEFR_BANDS,
    pack_number,
    parse_cefr_vocab_topic_name,
)

_POSITIONS_PER_PACK = 1000  # room above a pack's 100 cards


def pack_rank(topic_name: Optional[str]) -> Optional[int]:
    """``A1.3 Vocab`` -> 3, ``B1.10 Vocab`` -> 210; None when the name is not a pack."""
    number = pack_number(topic_name)
    band = parse_cefr_vocab_topic_name(topic_name)
    if number is None or band is None:
        return None
    return CEFR_BANDS.index(band) * 100 + number


def _pack_ranks(session: Session) -> dict[int, int]:
    """Rank by topic id, for the topics that are packs (a few dozen)."""
    ranks: dict[int, int] = {}
    packs = select(Topic.id, Topic.name).where(
        Topic.visibility == TopicVisibility.PUBLIC,
        Topic.word_type == TopicWordType.WORDS,
        Topic.name.like("%.% Vocab"),  # type: ignore[attr-defined]
    )
    for topic_id, name in session.exec(packs).all():
        rank = pack_rank(name)
        if rank is not None and topic_id is not None:
            ranks[int(topic_id)] = rank
    return ranks


def pack_keys(session: Session, concept_ids: Iterable[int]) -> dict[int, int]:
    """Each card's lowest pack key; cards without a place in a pack are left out."""
    ids = {int(i) for i in concept_ids}
    ranks = _pack_ranks(session)
    if not ids or not ranks:
        return {}
    rows = session.exec(
        select(ConceptTopic.concept_id, ConceptTopic.topic_id, ConceptTopic.position).where(
            ConceptTopic.topic_id.in_(ranks),  # type: ignore[attr-defined]
            ConceptTopic.concept_id.in_(ids),  # type: ignore[attr-defined]
            ConceptTopic.position.isnot(None),  # type: ignore[union-attr]
        )
    ).all()
    keys: dict[int, int] = {}
    for concept_id, topic_id, position in rows:
        key = ranks[int(topic_id)] * _POSITIONS_PER_PACK + int(position)
        if key < keys.get(int(concept_id), key + 1):
            keys[int(concept_id)] = key
    return keys


def pack_positions(session: Session, concept_ids: Iterable[int]) -> dict[int, int]:
    """Each card's position in its (lowest) pack: the ``#3`` printed on an export card."""
    return {
        concept_id: key % _POSITIONS_PER_PACK
        for concept_id, key in pack_keys(session, concept_ids).items()
    }


def pack_sort_key_subquery(session: Session):
    """``(concept_id, pack_key)`` for every card with a place in a pack, or None without packs.

    The rank is a CASE over the pack topic ids, so it runs the same on Postgres and SQLite.
    """
    ranks = _pack_ranks(session)
    if not ranks:
        return None
    rank = case(*[(ConceptTopic.topic_id == topic_id, value) for topic_id, value in ranks.items()])
    return (
        select(
            ConceptTopic.concept_id.label("concept_id"),  # type: ignore[attr-defined]
            func.min(rank * _POSITIONS_PER_PACK + ConceptTopic.position).label("pack_key"),
        )
        .where(
            ConceptTopic.topic_id.in_(ranks),  # type: ignore[attr-defined]
            ConceptTopic.position.isnot(None),  # type: ignore[union-attr]
        )
        .group_by(ConceptTopic.concept_id)
        .subquery("pack_order")
    )
