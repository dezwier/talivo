"""Pending co-owner invites must not become owners when the requester is deleted."""
import uuid
from datetime import datetime

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import Topic, User, UserTopic
from app.services.concept_service.acl import user_can_edit_topic
from app.services.topic_service.shared import get_first_owner_id_for_topic
from app.services.user_service import delete_user_account
from conftest import _create_user


def test_delete_account_cancels_pending_co_owner_invite_without_granting_access(
    client: TestClient,
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"share_owner_{suffix}", f"share_owner_{suffix}@example.com"
        )
        invitee = _create_user(
            session, f"share_inv_{suffix}", f"share_inv_{suffix}@example.com"
        )
        topic = Topic(
            name=f"private_{suffix}",
            visibility=TopicVisibility.PRIVATE,
        )
        session.add(topic)
        session.commit()
        session.refresh(topic)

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
        session.add(
            UserTopic(
                user_id=invitee.id,
                topic_id=topic.id,
                owner=True,  # pending co-owner invite
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.PENDING.value,
                share_requested_by_user_id=owner.id,
                share_requested_at=datetime.utcnow(),
            )
        )
        session.commit()
        owner_id = owner.id
        invitee_id = invitee.id
        topic_id = topic.id

    with Session(engine) as session:
        delete_user_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is None
        invite_row = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == invitee_id,
                UserTopic.topic_id == topic_id,
            )
        ).first()
        assert invite_row is not None
        assert invite_row.share_status == TopicShareStatus.CANCELLED.value
        assert invite_row.owner is False
        assert invite_row.share_requested_by_user_id is None
        assert user_can_edit_topic(session, topic_id, invitee_id) is False
        assert get_first_owner_id_for_topic(session, topic_id) is None


def test_pending_co_owner_with_cleared_requester_fk_cannot_edit(client: TestClient):
    """Defense in depth: PENDING + null requester must not match effective-owner ACL."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        invitee = _create_user(
            session, f"pend_acl_{suffix}", f"pend_acl_{suffix}@example.com"
        )
        topic = Topic(
            name=f"orphan_pending_{suffix}",
            visibility=TopicVisibility.PRIVATE,
        )
        session.add(topic)
        session.commit()
        session.refresh(topic)
        session.add(
            UserTopic(
                user_id=invitee.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.PENDING.value,
                share_requested_by_user_id=None,
            )
        )
        session.commit()
        invitee_id = invitee.id
        topic_id = topic.id

    with Session(engine) as session:
        assert user_can_edit_topic(session, topic_id, invitee_id) is False
        assert get_first_owner_id_for_topic(session, topic_id) is None
