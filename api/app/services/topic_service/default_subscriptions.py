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
    "Oxford A1 - Nouns",
    "Oxford A1 - Verbs",
    "Oxford A1 - Adjectives",
)


def ensure_default_topic_subscriptions(session: Session, user_id: int) -> None:
    """Subscribe a new user to starter public topic decks (idempotent)."""
    for name in DEFAULT_NEW_USER_TOPIC_NAMES:
        topic_ids = session.exec(
            select(Topic.id).where(func.lower(func.trim(Topic.name)) == name.lower())
        ).all()
        if not topic_ids:
            logger.warning("Default starter topic not found: %s", name)
            continue

        for row in topic_ids:
            topic_id = int(row[0]) if isinstance(row, tuple) else int(row)
            topic = session.get(Topic, topic_id)
            if topic is None or topic.visibility != TopicVisibility.PUBLIC:
                continue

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
