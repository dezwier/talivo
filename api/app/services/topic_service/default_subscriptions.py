"""Default topic subscriptions for newly registered users."""

from __future__ import annotations

import logging

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.topic import Topic
from app.models.user_topic import UserTopic

logger = logging.getLogger(__name__)

DEFAULT_NEW_USER_TOPIC_NAMES: tuple[str, ...] = (
    "A1 Vocab",
)
# Once A1 is split into packs (A1.1 Vocab, A1.2 Vocab, ...), new users get every A1 pack.
_DEFAULT_PACK_PREFIXES: tuple[str, ...] = ("a1.",)


def resolve_default_starter_topic_ids(session: Session) -> tuple[int, ...]:
    """Resolve public starter topic ids by exact case-insensitive name, or A1 pack name."""
    topic_ids: list[int] = []
    for name in DEFAULT_NEW_USER_TOPIC_NAMES:
        rows = session.exec(
            select(Topic.id).where(func.lower(func.trim(Topic.name)) == name.lower())
        ).all()
        if not rows:
            band = name.split()[0].lower()
            if f"{band}." in _DEFAULT_PACK_PREFIXES:
                rows = session.exec(
                    select(Topic.id)
                    .where(func.lower(func.trim(Topic.name)).like(f"{band}.% vocab"))
                    .order_by(Topic.name)
                ).all()
        if not rows:
            logger.warning("Default starter topic not found: %s", name)
            continue
        for row in rows:
            topic_id = int(row[0]) if isinstance(row, tuple) else int(row)
            topic = session.get(Topic, topic_id)
            if topic is not None and topic.visibility == TopicVisibility.PUBLIC:
                topic_ids.append(topic_id)
    return tuple(dict.fromkeys(topic_ids))


def ensure_default_topic_subscriptions(session: Session, user_id: int) -> None:
    """Subscribe a new user to starter public topic decks (idempotent)."""
    for topic_id in resolve_default_starter_topic_ids(session):
        user_topic = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == user_id,
                UserTopic.topic_id == topic_id,
            )
        ).first()
        if user_topic:
            if user_topic.owner or user_topic.subscribed:
                continue
            user_topic.subscribed = True
            session.add(user_topic)
            continue

        session.add(
            UserTopic(
                user_id=user_id,
                topic_id=topic_id,
                liked=False,
                subscribed=True,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )

    session.commit()
