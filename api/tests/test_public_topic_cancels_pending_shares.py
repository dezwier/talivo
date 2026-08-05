"""Publishing a topic must cancel pending share invites (not only accepted shares)."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.security import create_access_token
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import Topic, UserTopic
from conftest import _create_user, engine


def test_put_public_cancels_pending_co_owner_invite(client: TestClient):
    """Pending invitees must not be able to accept after the topic goes public."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"pubown_{suffix}", f"pubown_{suffix}@example.com")
        owner.is_admin = True
        session.add(owner)
        session.commit()
        session.refresh(owner)
        invitee = _create_user(session, f"pubinv_{suffix}", f"pubinv_{suffix}@example.com")
        session.commit()
        session.refresh(invitee)

        topic = Topic(name=f"PendingPub {suffix}", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )
        session.commit()
        session.refresh(topic)
        topic_id = topic.id
        owner_id = owner.id
        invitee_id = invitee.id

    token_o = create_access_token(data={"sub": str(owner_id)})
    token_i = create_access_token(data={"sub": str(invitee_id)})
    headers_o = {"Authorization": f"Bearer {token_o}"}
    headers_i = {"Authorization": f"Bearer {token_i}"}

    share = client.post(
        f"/api/v1/topics/{topic_id}/share",
        json={"target_user_id": invitee_id, "is_co_owner": True},
        headers=headers_o,
    )
    assert share.status_code == 200

    with Session(engine) as session:
        pending = session.exec(
            select(UserTopic).where(
                UserTopic.topic_id == topic_id,
                UserTopic.user_id == invitee_id,
            )
        ).first()
        assert pending is not None
        assert pending.share_status == TopicShareStatus.PENDING.value
        assert pending.shared is False
        assert pending.owner is True

    publish = client.put(
        f"/api/v1/topics/{topic_id}",
        json={"visibility": TopicVisibility.PUBLIC.value},
        headers=headers_o,
    )
    assert publish.status_code == 200
    assert publish.json()["visibility"] == TopicVisibility.PUBLIC.value

    with Session(engine) as session:
        row = session.exec(
            select(UserTopic).where(
                UserTopic.topic_id == topic_id,
                UserTopic.user_id == invitee_id,
            )
        ).first()
        assert row is not None
        assert row.share_status == TopicShareStatus.CANCELLED.value
        assert row.shared is False
        assert row.owner is False

    accept = client.post(
        f"/api/v1/topics/{topic_id}/share/accept",
        headers=headers_i,
    )
    assert accept.status_code == 404


def test_accept_share_on_public_topic_cancels_stale_pending(client: TestClient):
    """Defense in depth: accept must refuse and cancel if topic is already public."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"staleown_{suffix}", f"staleown_{suffix}@example.com")
        owner.is_admin = True
        session.add(owner)
        session.commit()
        session.refresh(owner)
        invitee = _create_user(session, f"staleinv_{suffix}", f"staleinv_{suffix}@example.com")
        session.commit()
        session.refresh(invitee)

        topic = Topic(name=f"AlreadyPub {suffix}", visibility=TopicVisibility.PUBLIC)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )
        # Simulate a stale pending row left behind before the publish cleanup fix.
        session.add(
            UserTopic(
                user_id=invitee.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.PENDING.value,
                share_requested_by_user_id=owner.id,
            )
        )
        session.commit()
        session.refresh(topic)
        topic_id = topic.id
        invitee_id = invitee.id

    token_i = create_access_token(data={"sub": str(invitee_id)})
    accept = client.post(
        f"/api/v1/topics/{topic_id}/share/accept",
        headers={"Authorization": f"Bearer {token_i}"},
    )
    assert accept.status_code == 400

    with Session(engine) as session:
        row = session.exec(
            select(UserTopic).where(
                UserTopic.topic_id == topic_id,
                UserTopic.user_id == invitee_id,
            )
        ).first()
        assert row is not None
        assert row.share_status == TopicShareStatus.CANCELLED.value
        assert row.owner is False
        assert row.shared is False
