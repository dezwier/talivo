"""Default topic subscriptions for newly registered users."""

from __future__ import annotations

import logging
from dataclasses import dataclass

from sqlalchemy import func, text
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

_STARTER_TOPIC_NAMES_LOWER = tuple(name.lower() for name in DEFAULT_NEW_USER_TOPIC_NAMES)


@dataclass(frozen=True)
class StarterTopicBackfillResult:
    topic_ids: tuple[int, ...]
    inserted: int
    updated: int


def resolve_default_starter_topic_ids(session: Session) -> tuple[int, ...]:
    """Resolve public starter topic ids by exact case-insensitive name."""
    topic_ids: list[int] = []
    for name in DEFAULT_NEW_USER_TOPIC_NAMES:
        rows = session.exec(
            select(Topic.id).where(func.lower(func.trim(Topic.name)) == name.lower())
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


def _scalar_count(result: object) -> int:
    if isinstance(result, tuple):
        return int(result[0])
    return int(result[0])  # type: ignore[index]


def backfill_default_topic_subscriptions(
    session: Session,
    *,
    dry_run: bool = False,
) -> StarterTopicBackfillResult:
    """Subscribe all existing users to starter public topic decks (idempotent)."""
    topic_ids = resolve_default_starter_topic_ids(session)
    if not topic_ids:
        return StarterTopicBackfillResult(topic_ids=(), inserted=0, updated=0)

    names_sql = ", ".join(repr(name) for name in _STARTER_TOPIC_NAMES_LOWER)
    topic_ids_sql = ", ".join(str(topic_id) for topic_id in topic_ids)

    pending_insert = session.exec(
        text(
            f"""
            SELECT COUNT(*)
            FROM "user" u
            CROSS JOIN topic t
            WHERE t.id IN ({topic_ids_sql})
              AND lower(trim(t.name)) IN ({names_sql})
              AND t.visibility = 'public'
              AND NOT EXISTS (
                  SELECT 1
                  FROM user_topic ut
                  WHERE ut.user_id = u.id
                    AND ut.topic_id = t.id
              )
            """
        )
    ).one()
    inserted = _scalar_count(pending_insert)

    pending_update = session.exec(
        text(
            f"""
            SELECT COUNT(*)
            FROM user_topic ut
            JOIN topic t ON t.id = ut.topic_id
            WHERE t.id IN ({topic_ids_sql})
              AND lower(trim(t.name)) IN ({names_sql})
              AND t.visibility = 'public'
              AND ut.owner = false
              AND ut.subscribed = false
            """
        )
    ).one()
    updated = _scalar_count(pending_update)

    if dry_run:
        return StarterTopicBackfillResult(topic_ids=topic_ids, inserted=inserted, updated=updated)

    if inserted:
        session.exec(
            text(
                f"""
                INSERT INTO user_topic (
                    user_id,
                    topic_id,
                    owner,
                    liked,
                    subscribed,
                    shared,
                    share_status
                )
                SELECT
                    u.id,
                    t.id,
                    false,
                    false,
                    true,
                    false,
                    'none'
                FROM "user" u
                CROSS JOIN topic t
                WHERE t.id IN ({topic_ids_sql})
                  AND lower(trim(t.name)) IN ({names_sql})
                  AND t.visibility = 'public'
                  AND NOT EXISTS (
                      SELECT 1
                      FROM user_topic ut
                      WHERE ut.user_id = u.id
                        AND ut.topic_id = t.id
                  )
                """
            )
        )

    if updated:
        session.exec(
            text(
                f"""
                UPDATE user_topic
                SET subscribed = true
                WHERE (user_id, topic_id) IN (
                    SELECT ut.user_id, ut.topic_id
                    FROM user_topic ut
                    JOIN topic t ON t.id = ut.topic_id
                    WHERE t.id IN ({topic_ids_sql})
                      AND lower(trim(t.name)) IN ({names_sql})
                      AND t.visibility = 'public'
                      AND ut.owner = false
                      AND ut.subscribed = false
                )
                """
            )
        )

    session.commit()
    return StarterTopicBackfillResult(topic_ids=topic_ids, inserted=inserted, updated=updated)
