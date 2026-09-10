"""Default starter topic subscriptions for new users."""

import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import Topic, User, UserTopic
from app.services.auth_service.login import create_oauth_user_with_identity
from app.services.topic_service.default_subscriptions import (
    DEFAULT_NEW_USER_TOPIC_NAMES,
    backfill_default_topic_subscriptions,
    ensure_default_topic_subscriptions,
)
from conftest import _create_user


def test_default_new_user_topic_names_is_a1_vocab_only():
    assert DEFAULT_NEW_USER_TOPIC_NAMES == ("A1 Vocab",)


def _create_starter_topics(session: Session) -> list[Topic]:
    topics: list[Topic] = []
    for name in DEFAULT_NEW_USER_TOPIC_NAMES:
        topics.append(
            Topic(
                name=name,
                visibility=TopicVisibility.PUBLIC,
                word_type=TopicWordType.WORDS,
            )
        )
    session.add_all(topics)
    session.commit()
    for topic in topics:
        session.refresh(topic)
    return topics


def test_ensure_default_topic_subscriptions_creates_follow_rows():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = _create_user(session, f"starter_{suffix}", f"starter_{suffix}@example.com")
        topics = _create_starter_topics(session)
        topic_ids = {topic.id for topic in topics}

        ensure_default_topic_subscriptions(session, user.id)

        rows = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == user.id,
                UserTopic.subscribed == True,  # noqa: E712
            )
        ).all()
        assert {row.topic_id for row in rows} == topic_ids


def test_ensure_default_topic_subscriptions_is_idempotent():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = _create_user(session, f"starter_idem_{suffix}", f"starter_idem_{suffix}@example.com")
        _create_starter_topics(session)

        ensure_default_topic_subscriptions(session, user.id)
        ensure_default_topic_subscriptions(session, user.id)

        rows = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == user.id,
                UserTopic.subscribed == True,  # noqa: E712
            )
        ).all()
        assert len(rows) == len(DEFAULT_NEW_USER_TOPIC_NAMES)


def test_register_subscribes_to_starter_topics(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        topics = _create_starter_topics(session)
        topic_ids = {topic.id for topic in topics}

    username = f"register_starter_{suffix}"
    response = client.post(
        "/api/v1/auth/register",
        json={
            "username": username,
            "email": f"{username}@example.com",
            "password": "password123",
            "native_language": "en",
            "learning_language": "",
            "full_name": None,
        },
    )
    assert response.status_code == 201

    with Session(engine) as session:
        user = session.exec(select(User).where(User.username == username)).first()
        assert user is not None
        rows = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == user.id,
                UserTopic.subscribed == True,  # noqa: E712
            )
        ).all()
        assert {row.topic_id for row in rows} == topic_ids


def test_create_oauth_user_subscribes_to_starter_topics():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        topics = _create_starter_topics(session)
        topic_ids = {topic.id for topic in topics}

        user = create_oauth_user_with_identity(
            session,
            provider="google",
            provider_user_id=f"google_{suffix}",
            username=f"oauth_starter_{suffix}",
            email=f"oauth_starter_{suffix}@example.com",
            lang_native="en",
            lang_learning="fr",
            full_name="OAuth Starter",
        )

        rows = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == user.id,
                UserTopic.subscribed == True,  # noqa: E712
            )
        ).all()
        assert {row.topic_id for row in rows} == topic_ids


def test_backfill_default_topic_subscriptions_subscribes_existing_users():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user_a = _create_user(session, f"backfill_a_{suffix}", f"backfill_a_{suffix}@example.com")
        user_b = _create_user(session, f"backfill_b_{suffix}", f"backfill_b_{suffix}@example.com")
        topics = _create_starter_topics(session)
        topic_ids = {topic.id for topic in topics}

        session.add(
            UserTopic(
                user_id=user_b.id,
                topic_id=topics[0].id,
                owner=False,
                liked=False,
                subscribed=False,
                shared=False,
            )
        )
        session.commit()

        result = backfill_default_topic_subscriptions(session)
        assert set(result.topic_ids) == topic_ids
        assert result.inserted == 1
        assert result.updated == 1

        for user_id in (user_a.id, user_b.id):
            rows = session.exec(
                select(UserTopic).where(
                    UserTopic.user_id == user_id,
                    UserTopic.subscribed == True,  # noqa: E712
                )
            ).all()
            assert {row.topic_id for row in rows} == topic_ids


def test_backfill_default_topic_subscriptions_dry_run_does_not_write():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = _create_user(session, f"backfill_dry_{suffix}", f"backfill_dry_{suffix}@example.com")
        _create_starter_topics(session)

        result = backfill_default_topic_subscriptions(session, dry_run=True)
        assert result.inserted == 1
        assert result.updated == 0

        rows = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == user.id,
                UserTopic.subscribed == True,  # noqa: E712
            )
        ).all()
        assert rows == []


def test_backfill_default_topic_subscriptions_is_idempotent():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        _create_user(session, f"backfill_idem_{suffix}", f"backfill_idem_{suffix}@example.com")
        _create_starter_topics(session)

        first = backfill_default_topic_subscriptions(session)
        second = backfill_default_topic_subscriptions(session)
        assert first.inserted == 1
        assert second.inserted == 0
        assert second.updated == 0
