"""Merge per-POS public Vocab CEFR topics into one topic per band."""

from __future__ import annotations

import logging
import re
from collections import defaultdict
from dataclasses import dataclass
from typing import Optional

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicShareStatus, TopicVisibility, TopicWordType
from app.models.topic import Topic
from app.models.user import User
from app.models.user_notification import UserNotification
from app.models.user_topic import UserTopic
from app.services.concept_service.cefr_topics import (
    CEFR_BANDS,
    cefr_vocab_topic_name,
    normalize_cefr_band,
    parse_cefr_vocab_topic_name,
)

logger = logging.getLogger(__name__)

PUBLIC_VOCAB_OWNER_USER_ID = 7
_LEGACY_POS_NAME_RE = re.compile(
    r"^Vocab\s+(A1|A2|B1|B2|C1|C2)\s+-",
    re.IGNORECASE,
)
_SHARE_RANK = {
    TopicShareStatus.ACCEPTED.value: 4,
    TopicShareStatus.PENDING.value: 3,
    TopicShareStatus.DECLINED.value: 2,
    TopicShareStatus.CANCELLED.value: 1,
    TopicShareStatus.NONE.value: 0,
}


@dataclass(frozen=True)
class CefrVocabMergeResult:
    keeper_ids: dict[str, int]
    deleted_topic_ids: tuple[int, ...]
    remapped_concept_links: int
    cefr_aligned: int


def merge_cefr_pos_topics(session: Session) -> CefrVocabMergeResult:
    """Collapse public ``Vocab {band} - {POS}`` topics into ``{band} Vocab``."""
    public_topics = session.exec(
        select(Topic).where(Topic.visibility == TopicVisibility.PUBLIC)
    ).all()
    sources_by_band: dict[str, list[Topic]] = defaultdict(list)
    canonical_by_band: dict[str, list[Topic]] = defaultdict(list)
    for topic in public_topics:
        name = (topic.name or "").strip()
        legacy = _LEGACY_POS_NAME_RE.match(name)
        if legacy:
            sources_by_band[legacy.group(1).upper()].append(topic)
            continue
        band = parse_cefr_vocab_topic_name(name)
        if band and _is_canonical_name(name, band):
            canonical_by_band[band].append(topic)

    keeper_ids: dict[str, int] = {}
    deleted: list[int] = []
    remapped = 0
    for band in CEFR_BANDS:
        sources = list(sources_by_band.get(band, []))
        canonicals = list(canonical_by_band.get(band, []))
        keeper = _choose_keeper(session, band, sources, canonicals)
        if keeper is None:
            continue
        assert keeper.id is not None
        keeper_id = int(keeper.id)
        keeper.name = cefr_vocab_topic_name(band)
        keeper.description = f"Learner vocabulary ({band})."
        keeper.word_type = TopicWordType.WORDS
        keeper.visibility = TopicVisibility.PUBLIC
        session.add(keeper)

        source_ids = [
            int(topic.id)
            for topic in sources + canonicals
            if topic.id is not None and int(topic.id) != keeper_id
        ]
        remapped += _repoint_concept_topics(session, source_ids, keeper_id)
        _merge_user_topics(session, source_ids, keeper_id)
        _repoint_notifications(session, source_ids, keeper_id)
        for topic_id in source_ids:
            _delete_topic(session, topic_id)
            deleted.append(topic_id)
        keeper_ids[band] = keeper_id

    aligned = _align_concept_cefr_after_merge(session, keeper_ids)
    session.flush()
    logger.info(
        "Merged CEFR vocab topics: keepers=%s deleted=%s remapped_links=%s aligned=%s",
        keeper_ids,
        deleted,
        remapped,
        aligned,
    )
    return CefrVocabMergeResult(
        keeper_ids=keeper_ids,
        deleted_topic_ids=tuple(deleted),
        remapped_concept_links=remapped,
        cefr_aligned=aligned,
    )


def _is_canonical_name(name: str, band: str) -> bool:
    return name.strip().lower() == cefr_vocab_topic_name(band).lower()


def _concept_link_count(session: Session, topic_id: int) -> int:
    row = session.exec(
        select(func.count()).select_from(ConceptTopic).where(
            ConceptTopic.topic_id == topic_id
        )
    ).one()
    if isinstance(row, tuple):
        return int(row[0])
    return int(row)


def _choose_keeper(
    session: Session,
    band: str,
    sources: list[Topic],
    canonicals: list[Topic],
) -> Optional[Topic]:
    if canonicals:
        canonicals.sort(key=lambda topic: int(topic.id or 0))
        return canonicals[0]
    if not sources:
        return None
    scored: list[tuple[int, int, Topic]] = []
    for topic in sources:
        assert topic.id is not None
        nouns_boost = 1 if "noun" in (topic.name or "").lower() else 0
        scored.append((_concept_link_count(session, int(topic.id)), nouns_boost, topic))
    scored.sort(key=lambda item: (item[0], item[1], -int(item[2].id or 0)), reverse=True)
    return scored[0][2]


def _repoint_concept_topics(
    session: Session, source_ids: list[int], keeper_id: int
) -> int:
    if not source_ids:
        return 0
    existing = {
        int(row.concept_id)
        for row in session.exec(
            select(ConceptTopic).where(ConceptTopic.topic_id == keeper_id)
        ).all()
    }
    moved = 0
    source_links = session.exec(
        select(ConceptTopic).where(ConceptTopic.topic_id.in_(source_ids))
    ).all()
    for link in source_links:
        if int(link.concept_id) not in existing:
            session.add(
                ConceptTopic(concept_id=int(link.concept_id), topic_id=keeper_id)
            )
            existing.add(int(link.concept_id))
            moved += 1
        session.delete(link)
    return moved


def _preferred_share_status(left: str, right: str) -> str:
    left_rank = _SHARE_RANK.get(left, 0)
    right_rank = _SHARE_RANK.get(right, 0)
    return left if left_rank >= right_rank else right


def _merge_user_topics(
    session: Session, source_ids: list[int], keeper_id: int
) -> None:
    if not source_ids:
        return
    source_rows = session.exec(
        select(UserTopic).where(UserTopic.topic_id.in_(source_ids))
    ).all()
    keeper_rows = {
        int(row.user_id): row
        for row in session.exec(
            select(UserTopic).where(UserTopic.topic_id == keeper_id)
        ).all()
    }
    by_user: dict[int, list[UserTopic]] = defaultdict(list)
    for row in source_rows:
        by_user[int(row.user_id)].append(row)

    for user_id, rows in by_user.items():
        keeper = keeper_rows.get(user_id)
        owner = any(row.owner for row in rows) or (keeper.owner if keeper else False)
        liked = any(row.liked for row in rows) or (keeper.liked if keeper else False)
        subscribed = any(row.subscribed for row in rows) or (
            keeper.subscribed if keeper else False
        )
        shared = any(row.shared for row in rows) or (keeper.shared if keeper else False)
        share_status = keeper.share_status if keeper else TopicShareStatus.NONE.value
        share_requested_by = keeper.share_requested_by_user_id if keeper else None
        share_requested_at = keeper.share_requested_at if keeper else None
        share_responded_at = keeper.share_responded_at if keeper else None
        for row in rows:
            share_status = _preferred_share_status(share_status, row.share_status)
            if share_requested_by is None:
                share_requested_by = row.share_requested_by_user_id
            if share_requested_at is None:
                share_requested_at = row.share_requested_at
            if share_responded_at is None:
                share_responded_at = row.share_responded_at
        if keeper is None:
            keeper = UserTopic(
                user_id=user_id,
                topic_id=keeper_id,
                owner=owner,
                liked=liked,
                subscribed=subscribed,
                shared=shared,
                share_status=share_status,
                share_requested_by_user_id=share_requested_by,
                share_requested_at=share_requested_at,
                share_responded_at=share_responded_at,
            )
            session.add(keeper)
            keeper_rows[user_id] = keeper
        else:
            keeper.owner = owner
            keeper.liked = liked
            keeper.subscribed = subscribed
            keeper.shared = shared
            keeper.share_status = share_status
            keeper.share_requested_by_user_id = share_requested_by
            keeper.share_requested_at = share_requested_at
            keeper.share_responded_at = share_responded_at
            session.add(keeper)
        for row in rows:
            session.delete(row)


def _repoint_notifications(
    session: Session, source_ids: list[int], keeper_id: int
) -> None:
    if not source_ids:
        return
    rows = session.exec(
        select(UserNotification).where(UserNotification.topic_id.in_(source_ids))
    ).all()
    for row in rows:
        row.topic_id = keeper_id
        session.add(row)


def _delete_topic(session: Session, topic_id: int) -> None:
    leftover_links = session.exec(
        select(ConceptTopic).where(ConceptTopic.topic_id == topic_id)
    ).all()
    for link in leftover_links:
        session.delete(link)
    leftover_user = session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic_id)
    ).all()
    for row in leftover_user:
        session.delete(row)
    topic = session.get(Topic, topic_id)
    if topic is not None:
        session.delete(topic)


def _ensure_keeper_for_band(session: Session, band: str, keeper_ids: dict[str, int]) -> Optional[int]:
    if band in keeper_ids:
        return keeper_ids[band]
    existing = session.exec(
        select(Topic).where(Topic.visibility == TopicVisibility.PUBLIC)
    ).all()
    for topic in existing:
        if topic.id is None:
            continue
        if (topic.name or "").strip().lower() == cefr_vocab_topic_name(band).lower():
            keeper_ids[band] = int(topic.id)
            return int(topic.id)
    topic = Topic(
        name=cefr_vocab_topic_name(band),
        description=f"Learner vocabulary ({band}).",
        visibility=TopicVisibility.PUBLIC,
        word_type=TopicWordType.WORDS,
    )
    session.add(topic)
    session.flush()
    assert topic.id is not None
    owner = session.get(User, PUBLIC_VOCAB_OWNER_USER_ID)
    if owner is not None:
        session.add(
            UserTopic(
                user_id=PUBLIC_VOCAB_OWNER_USER_ID,
                topic_id=int(topic.id),
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )
    keeper_ids[band] = int(topic.id)
    return int(topic.id)


def _align_concept_cefr_after_merge(
    session: Session, keeper_ids: dict[str, int]
) -> int:
    aligned = 0
    mismatches = 0
    band_by_topic_id = {topic_id: band for band, topic_id in keeper_ids.items()}

    for band, topic_id in keeper_ids.items():
        links = session.exec(
            select(ConceptTopic).where(ConceptTopic.topic_id == topic_id)
        ).all()
        for link in links:
            concept = session.get(Concept, link.concept_id)
            if concept is None:
                continue
            current = normalize_cefr_band(concept.cefr)
            if current != band:
                if current is not None:
                    mismatches += 1
                concept.cefr = band
                session.add(concept)
                aligned += 1

    concepts_with_cefr = session.exec(
        select(Concept).where(Concept.cefr.isnot(None), Concept.cefr != "")
    ).all()
    linked_by_concept: dict[int, set[int]] = defaultdict(set)
    all_keeper_ids = list(keeper_ids.values())
    if all_keeper_ids:
        for link in session.exec(
            select(ConceptTopic).where(ConceptTopic.topic_id.in_(all_keeper_ids))
        ).all():
            linked_by_concept[int(link.concept_id)].add(int(link.topic_id))

    for concept in concepts_with_cefr:
        if concept.id is None:
            continue
        band = normalize_cefr_band(concept.cefr)
        if not band:
            continue
        topic_id = _ensure_keeper_for_band(session, band, keeper_ids)
        if topic_id is None:
            continue
        current_links = linked_by_concept.get(int(concept.id), set())
        extra = [tid for tid in current_links if band_by_topic_id.get(tid) not in (None, band)]
        for extra_id in extra:
            extra_link = session.exec(
                select(ConceptTopic).where(
                    ConceptTopic.concept_id == concept.id,
                    ConceptTopic.topic_id == extra_id,
                )
            ).first()
            if extra_link is not None:
                session.delete(extra_link)
            current_links.discard(extra_id)
            mismatches += 1
        if topic_id not in current_links:
            session.add(ConceptTopic(concept_id=int(concept.id), topic_id=topic_id))
            current_links.add(topic_id)
            linked_by_concept[int(concept.id)] = current_links
            aligned += 1
        band_by_topic_id[topic_id] = band

    if mismatches:
        logger.warning("CEFR/topic mismatches adjusted during merge: %s", mismatches)
    return aligned
