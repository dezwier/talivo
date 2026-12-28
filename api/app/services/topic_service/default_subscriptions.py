"""Default topic subscriptions for newly registered users."""

from __future__ import annotations

import logging

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.enums import TopicShareStatus, TopicVisibility, TopicWordType
from app.models.topic import Topic
from app.models.user_topic import UserTopic

logger = logging.getLogger(__name__)

# New users follow the first A1 pack only; they add the next packs themselves.
DEFAULT_NEW_USER_TOPIC_NAMES: tuple[str, ...] = (
    "A1.1 Vocab",
)


# In Phrases they follow this public sentences deck (migration 249 did the same for the users
# there were then).
DEFAULT_NEW_USER_PHRASE_TOPIC_NAMES: tuple[str, ...] = (
    "History",
)


def _public_topic_ids(session: Session, names: tuple[str, ...], *, words: bool) -> tuple[int, ...]:
    """Public decks of that kind by exact case-insensitive name. A deck without a kind is a
    sentences deck."""
    topic_ids: list[int] = []
    for name in names:
        rows = session.exec(
            select(Topic.id).where(func.lower(func.trim(Topic.name)) == name.lower())
        ).all()
        if not rows:
            logger.warning("Default starter topic not found: %s", name)
            continue
        for row in rows:
            topic_id = int(row[0]) if isinstance(row, tuple) else int(row)
            topic = session.get(Topic, topic_id)
            if topic is None or topic.visibility != TopicVisibility.PUBLIC:
                continue
            if (topic.word_type == TopicWordType.WORDS.value) == words:
                topic_ids.append(topic_id)
    return tuple(dict.fromkeys(topic_ids))


def resolve_default_starter_topic_ids(session: Session) -> tuple[int, ...]:
    """The starter packs: the public words decks a new user follows."""
    return _public_topic_ids(session, DEFAULT_NEW_USER_TOPIC_NAMES, words=True)


def resolve_default_phrase_topic_ids(session: Session) -> tuple[int, ...]:
    """The public sentences decks a new user follows."""
    return _public_topic_ids(session, DEFAULT_NEW_USER_PHRASE_TOPIC_NAMES, words=False)


def ensure_default_topic_subscriptions(session: Session, user_id: int) -> None:
    """Subscribe a new user to the starter packs and the default Phrases deck (idempotent)."""
    for topic_id in (*resolve_default_starter_topic_ids(session), *resolve_default_phrase_topic_ids(session)):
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
