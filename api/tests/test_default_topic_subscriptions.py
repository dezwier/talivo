"""Default starter topic subscriptions for new users."""

import uuid

from factories import make_user
from fastapi.testclient import TestClient
from lfd_account import Claims
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import Topic, User, UserTopic
from app.services.topic_service.default_subscriptions import (
    DEFAULT_NEW_USER_PHRASE_TOPIC_NAMES,
    DEFAULT_NEW_USER_TOPIC_NAMES,
    ensure_default_topic_subscriptions,
    resolve_default_starter_topic_ids,
)


def test_default_new_user_topic_names_is_the_first_a1_pack_only():
    assert DEFAULT_NEW_USER_TOPIC_NAMES == ("A1.1 Vocab",)


def test_a_new_user_follows_the_public_history_phrases_deck():
    assert DEFAULT_NEW_USER_PHRASE_TOPIC_NAMES == ("History",)
    with Session(engine) as session:
        history = Topic(name="History", visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.SENTENCES)
        private = Topic(name="History", visibility=TopicVisibility.PRIVATE, word_type=TopicWordType.SENTENCES)
        words = Topic(name="History", visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
        session.add_all([history, private, words])
        session.commit()
        user = make_user(session, prefix="phrases_starter")

        ensure_default_topic_subscriptions(session, user.id)

        followed = set(
            session.exec(
                select(UserTopic.topic_id).where(
                    UserTopic.user_id == user.id,
                    UserTopic.subscribed == True,  # noqa: E712
                )
            ).all()
        )
        assert history.id in followed
        assert not {private.id, words.id} & followed
        # The starter packs (first learner, pack order) stay the words ones.
        assert history.id not in resolve_default_starter_topic_ids(session)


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
    with Session(engine) as session:
        user = make_user(session, prefix="starter")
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
    with Session(engine) as session:
        user = make_user(session, prefix="starter_idem")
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


def test_new_firebase_user_subscribes_to_starter_topics(client: TestClient, monkeypatch):
    suffix = uuid.uuid4().hex[:8]
    claims = {"uid": f"uid_{suffix}", "email": f"starter_{suffix}@example.com",
              "email_verified": True, "sign_in_provider": "google", "name": None, "picture": None}
    monkeypatch.setattr(
        "lfd_account.firebase.verify_id_token",
        lambda _token: Claims(uid=claims["uid"], email=claims["email"], email_verified=True)
    )
    with Session(engine) as session:
        topics = _create_starter_topics(session)
        topic_ids = {topic.id for topic in topics}

    response = client.post("/api/v1/auth/firebase", json={"id_token": "t"})
    assert response.status_code == 200
    with Session(engine) as session:
        user = session.exec(select(User).where(User.firebase_uid == claims["uid"])).one()

        rows = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == user.id,
                UserTopic.subscribed == True,  # noqa: E712
            )
        ).all()
        assert {row.topic_id for row in rows} == topic_ids
