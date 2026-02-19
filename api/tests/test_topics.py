"""Topics endpoints: list, get by id, create (auth)."""
from fastapi.testclient import TestClient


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
