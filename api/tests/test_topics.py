"""Topics endpoints: list, get by id, create (auth)."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.security import create_access_token
from app.models.enums import TopicVisibility
from app.models.models import Concept, ConceptTopic, Topic, UserTopic
from conftest import _create_user, engine


def test_get_topics_public_returns_200(client: TestClient):
    """GET /api/v1/topics?only_public=true returns 200 and topics list."""
    response = client.get("/api/v1/topics", params={"only_public": True})
    assert response.status_code == 200
    data = response.json()
    assert "topics" in data
    assert isinstance(data["topics"], list)


def test_get_topics_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """GET /api/v1/topics with auth returns 200."""
    response = client.get(
        "/api/v1/topics",
        params={"only_own": False, "only_public": False},
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "topics" in data


def test_get_topics_own_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """GET /api/v1/topics?only_own=true with auth returns 200."""
    response = client.get(
        "/api/v1/topics",
        params={"only_own": True},
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "topics" in data
    assert isinstance(data["topics"], list)


def test_post_topic_requires_auth(client: TestClient):
    """POST /api/v1/topics without token returns 401 or 403."""
    response = client.post(
        "/api/v1/topics",
        json={"name": "Test Topic", "description": "", "visibility": "private"},
    )
    assert response.status_code in (401, 403)


def test_post_topic_with_auth_returns_201(client: TestClient, test_user, auth_headers: dict):
    """POST /api/v1/topics with auth creates topic and returns 201."""
    user, _ = test_user
    response = client.post(
        "/api/v1/topics",
        json={
            "name": "Test Island",
            "description": "Desc",
            "icon": None,
            "user_id": user.id,
            "visibility": "private",
        },
        headers=auth_headers,
    )
    assert response.status_code == 201
    data = response.json()
    assert data["name"] == "Test Island"
    assert "id" in data


def test_get_topic_by_id_returns_200(client: TestClient, test_user, auth_headers: dict):
    """Create topic then GET /api/v1/topics/{id} returns 200."""
    user, _ = test_user
    create = client.post(
        "/api/v1/topics",
        json={
            "name": "Get By Id Topic",
            "description": "",
            "icon": None,
            "user_id": user.id,
            "visibility": "private",
        },
        headers=auth_headers,
    )
    assert create.status_code == 201
    topic_id = create.json()["id"]
    response = client.get(f"/api/v1/topics/{topic_id}", headers=auth_headers)
    assert response.status_code == 200
    assert response.json()["id"] == topic_id
    assert response.json()["name"] == "Get By Id Topic"


def test_post_leave_shared_as_owner_returns_400(
    client: TestClient, test_user, auth_headers: dict
):
    """Recipient-only endpoint: owner gets 400."""
    user, _ = test_user
    create = client.post(
        "/api/v1/topics",
        json={
            "name": "Private For Leave",
            "description": "",
            "icon": None,
            "user_id": user.id,
            "visibility": "private",
        },
        headers=auth_headers,
    )
    assert create.status_code == 201
    topic_id = create.json()["id"]
    response = client.post(
        f"/api/v1/topics/{topic_id}/leave-shared",
        headers=auth_headers,
    )
    assert response.status_code == 400
    assert "owner" in response.json()["detail"].lower()


def test_post_leave_shared_without_share_returns_404(
    client: TestClient, test_user, auth_headers: dict
):
    """Another user's private topic: not shared with caller -> 404."""
    user_a, headers_a = test_user
    create = client.post(
        "/api/v1/topics",
        json={
            "name": "Not Shared With B",
            "description": "",
            "icon": None,
            "user_id": user_a.id,
            "visibility": "private",
        },
        headers=headers_a,
    )
    assert create.status_code == 201
    topic_id = create.json()["id"]

    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user_b = _create_user(
            session,
            username=f"other_{suffix}",
            email=f"other_{suffix}@example.com",
        )
    token_b = create_access_token(data={"sub": str(user_b.id)})
    headers_b = {"Authorization": f"Bearer {token_b}"}

    response = client.post(
        f"/api/v1/topics/{topic_id}/leave-shared",
        headers=headers_b,
    )
    assert response.status_code == 404


def test_post_share_viewer_put_concept_forbidden(client: TestClient):
    """Shared as viewer (not co-owner): cannot update another user's concept on that topic."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"own_{suffix}", f"own_{suffix}@example.com")
        owner.is_admin = True
        session.add(owner)
        session.commit()
        session.refresh(owner)
        viewer = _create_user(session, f"view_{suffix}", f"view_{suffix}@example.com")
        session.commit()
        session.refresh(viewer)

        topic = Topic(name="ShareView", visibility=TopicVisibility.PRIVATE)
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
        concept = Concept(user_id=owner.id, term="alpha")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        session.commit()
        session.refresh(topic)
        session.refresh(concept)
        topic_id = topic.id
        concept_id = concept.id
        owner_id = owner.id
        viewer_id = viewer.id

    token_o = create_access_token(data={"sub": str(owner_id)})
    token_v = create_access_token(data={"sub": str(viewer_id)})
    headers_o = {"Authorization": f"Bearer {token_o}"}
    headers_v = {"Authorization": f"Bearer {token_v}"}

    share = client.post(
        f"/api/v1/topics/{topic_id}/share",
        json={"target_user_id": viewer_id, "is_co_owner": False},
        headers=headers_o,
    )
    assert share.status_code == 200

    upd = client.put(
        f"/api/v1/concepts/{concept_id}",
        json={"term": "beta"},
        headers=headers_v,
    )
    assert upd.status_code == 403


def test_post_share_co_owner_put_concept_ok(client: TestClient):
    """Shared as co-owner: can update another user's concept on that topic."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"own2_{suffix}", f"own2_{suffix}@example.com")
        owner.is_admin = True
        session.add(owner)
        session.commit()
        session.refresh(owner)
        co_owner = _create_user(session, f"co_{suffix}", f"co_{suffix}@example.com")
        session.commit()
        session.refresh(co_owner)

        topic = Topic(name="ShareCo", visibility=TopicVisibility.PRIVATE)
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
        concept = Concept(user_id=owner.id, term="gamma")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        session.commit()
        session.refresh(topic)
        session.refresh(concept)
        topic_id = topic.id
        concept_id = concept.id
        owner_id = owner.id
        co_id = co_owner.id

    token_o = create_access_token(data={"sub": str(owner_id)})
    token_c = create_access_token(data={"sub": str(co_id)})
    headers_o = {"Authorization": f"Bearer {token_o}"}
    headers_c = {"Authorization": f"Bearer {token_c}"}

    share = client.post(
        f"/api/v1/topics/{topic_id}/share",
        json={"target_user_id": co_id, "is_co_owner": True},
        headers=headers_o,
    )
    assert share.status_code == 200

    accept = client.post(
        f"/api/v1/topics/{topic_id}/share/accept",
        headers=headers_c,
    )
    assert accept.status_code == 200

    upd = client.put(
        f"/api/v1/concepts/{concept_id}",
        json={"term": "delta"},
        headers=headers_c,
    )
    assert upd.status_code == 200
    assert upd.json()["term"] == "delta"


def test_post_leave_shared_as_co_owner_returns_200(client: TestClient):
    """Co-owner (not first owner) can leave a shared private topic."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"own3_{suffix}", f"own3_{suffix}@example.com")
        owner.is_admin = True
        session.add(owner)
        session.commit()
        session.refresh(owner)
        co_owner = _create_user(session, f"co2_{suffix}", f"co2_{suffix}@example.com")
        session.commit()
        session.refresh(co_owner)

        topic = Topic(name="LeaveCo", visibility=TopicVisibility.PRIVATE)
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
        session.refresh(topic)
        topic_id = topic.id
        owner_id = owner.id
        co_id = co_owner.id

    token_o = create_access_token(data={"sub": str(owner_id)})
    token_c = create_access_token(data={"sub": str(co_id)})
    headers_o = {"Authorization": f"Bearer {token_o}"}
    headers_c = {"Authorization": f"Bearer {token_c}"}

    share = client.post(
        f"/api/v1/topics/{topic_id}/share",
        json={"target_user_id": co_id, "is_co_owner": True},
        headers=headers_o,
    )
    assert share.status_code == 200

    accept = client.post(
        f"/api/v1/topics/{topic_id}/share/accept",
        headers=headers_c,
    )
    assert accept.status_code == 200

    leave = client.post(
        f"/api/v1/topics/{topic_id}/leave-shared",
        headers=headers_c,
    )
    assert leave.status_code == 200


def test_put_topic_as_co_owner_updates_name(client: TestClient):
    """Co-owner may update topic settings (PUT)."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"own4_{suffix}", f"own4_{suffix}@example.com")
        owner.is_admin = True
        session.add(owner)
        session.commit()
        session.refresh(owner)
        co_owner = _create_user(session, f"co3_{suffix}", f"co3_{suffix}@example.com")
        session.commit()
        session.refresh(co_owner)

        topic = Topic(name="CoEdit", visibility=TopicVisibility.PRIVATE)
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
        session.refresh(topic)
        topic_id = topic.id
        owner_id = owner.id
        co_id = co_owner.id

    token_o = create_access_token(data={"sub": str(owner_id)})
    token_c = create_access_token(data={"sub": str(co_id)})
    headers_o = {"Authorization": f"Bearer {token_o}"}
    headers_c = {"Authorization": f"Bearer {token_c}"}

    share = client.post(
        f"/api/v1/topics/{topic_id}/share",
        json={"target_user_id": co_id, "is_co_owner": True},
        headers=headers_o,
    )
    assert share.status_code == 200

    accept = client.post(
        f"/api/v1/topics/{topic_id}/share/accept",
        headers=headers_c,
    )
    assert accept.status_code == 200

    upd = client.put(
        f"/api/v1/topics/{topic_id}",
        json={"name": "CoEditedName"},
        headers=headers_c,
    )
    assert upd.status_code == 200
    assert upd.json()["name"] == "CoEditedName"
