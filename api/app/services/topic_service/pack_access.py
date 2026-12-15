"""Premium vocab packs. A free user follows and learns only the free packs (admin setting
``free_vocab_packs``, default ``A1.1``); every other pack is a preview: its cards show in the
dictionary, but it cannot be followed, lessons draw no new cards from it and it does not
export. Cards a user already learns stay in their reviews. Premium (and admins) have all.
"""

from __future__ import annotations

from typing import Optional

from sqlmodel import Session, col, select

from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import User
from app.models.topic import Topic
from app.services.concept_service.cefr_topics import pack_number, parse_cefr_vocab_topic_name
from app.services.platform_config.registry import PlatformConfigKey
from app.services.platform_config.service import get_str
from app.services.subscription_service import is_user_subscriber

PREMIUM_REQUIRED = "premium_required"


def pack_code(topic_name: Optional[str]) -> Optional[str]:
    """``A1.3 Vocab`` -> ``A1.3``; None when the name is not a pack."""
    number = pack_number(topic_name)
    band = parse_cefr_vocab_topic_name(topic_name)
    if number is None or band is None:
        return None
    return f"{band}.{number}"


def free_pack_codes() -> frozenset[str]:
    raw = get_str(PlatformConfigKey.FREE_VOCAB_PACKS)
    return frozenset(code.strip().upper() for code in raw.split(",") if code.strip())


def is_premium_pack(topic: Topic) -> bool:
    """A public pack outside the free packs."""
    if topic.visibility != TopicVisibility.PUBLIC:
        return False
    code = pack_code(topic.name)
    return code is not None and code not in free_pack_codes()


def has_all_packs(session: Session, user: Optional[User]) -> bool:
    if user is None or user.id is None:
        return False
    return bool(getattr(user, "is_admin", False)) or is_user_subscriber(session, user.id)


def is_locked_for(session: Session, topic: Topic, user: Optional[User]) -> bool:
    return is_premium_pack(topic) and not has_all_packs(session, user)


def _pack_ids(session: Session) -> tuple[list[int], list[int]]:
    """(premium pack ids, free pack ids)."""
    premium: list[int] = []
    free: list[int] = []
    rows = session.exec(
        select(Topic).where(
            Topic.visibility == TopicVisibility.PUBLIC,
            Topic.word_type == TopicWordType.WORDS,
            col(Topic.name).like("%.% Vocab"),
        )
    ).all()
    for topic in rows:
        if topic.id is None or pack_code(topic.name) is None:
            continue
        (premium if is_premium_pack(topic) else free).append(int(topic.id))
    return premium, free


def locked_concept_ids_query(session: Session, user: Optional[User]):
    """The cards a user may not start: in a premium pack and in no free pack. None when the
    user has every pack (nothing to exclude)."""
    if has_all_packs(session, user):
        return None
    premium, free = _pack_ids(session)
    if not premium:
        return None
    query = select(ConceptTopic.concept_id).where(col(ConceptTopic.topic_id).in_(premium))
    if free:
        query = query.where(
            col(ConceptTopic.concept_id).not_in(
                select(ConceptTopic.concept_id).where(col(ConceptTopic.topic_id).in_(free))
            )
        )
    return query


def drop_locked(session: Session, user: Optional[User], concept_ids: list[int]) -> list[int]:
    """``concept_ids`` without the cards the user may not start, in the same order."""
    locked_query = locked_concept_ids_query(session, user)
    if locked_query is None or not concept_ids:
        return concept_ids
    locked = set(
        session.exec(locked_query.where(col(ConceptTopic.concept_id).in_(concept_ids))).all()
    )
    return [i for i in concept_ids if i not in locked]
