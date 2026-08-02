"""Private topics must not be likable (or readable via like) by outsiders."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.security import create_access_token
from app.models.enums import TopicVisibility
from app.models.models import Topic, UserTopic
from conftest import _create_user, engine


def test_like_private_topic_not_shared_returns_404(client: TestClient):
    """Outsider cannot like a private topic or learn its name via the like response."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"like_owner_{suffix}", f"like_owner_{suffix}@example.com")
        outsider = _create_user(
            session, f"like_out_{suffix}", f"like_out_{suffix}@example.com"
        )
        topic = Topic(
            name=f"Secret Island {suffix}",
            description="private notes",
            visibility=TopicVisibility.PRIVATE,
        )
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
            )
        )
        session.commit()
        topic_id = topic.id
        outsider_id = outsider.id

    outsider_headers = {
        "Authorization": f"Bearer {create_access_token(data={'sub': str(outsider_id)})}"
    }
    response = client.post(f"/api/v1/topics/{topic_id}/like", headers=outsider_headers)
    assert response.status_code == 404
    assert "Secret Island" not in response.text

    with Session(engine) as session:
        outsider_row = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == outsider_id,
                UserTopic.topic_id == topic_id,
            )
        ).first()
        assert outsider_row is None
        liked_count = len(
            session.exec(
                select(UserTopic).where(
                    UserTopic.topic_id == topic_id,
                    UserTopic.liked == True,  # noqa: E712
                )
            ).all()
        )
        assert liked_count == 0


def test_owner_can_like_private_topic(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"like_own2_{suffix}", f"like_own2_{suffix}@example.com")
        topic = Topic(name=f"My Private {suffix}", visibility=TopicVisibility.PRIVATE)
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
            )
        )
        session.commit()
        topic_id = topic.id
        owner_id = owner.id

    owner_headers = {
        "Authorization": f"Bearer {create_access_token(data={'sub': str(owner_id)})}"
    }
    response = client.post(f"/api/v1/topics/{topic_id}/like", headers=owner_headers)
    assert response.status_code == 200
    assert response.json()["user_liked"] is True
