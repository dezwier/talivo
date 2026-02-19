"""Critical path tests: topics list and concepts/dictionary with auth."""
import pytest
from fastapi.testclient import TestClient


def test_get_topics_with_auth_returns_200(
    client: TestClient, auth_headers: dict
):
    """GET /api/v1/topics with valid token returns 200 and list shape."""
    response = client.get(
        "/api/v1/topics",
        params={"only_own": False, "only_public": False},
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "topics" in data
    assert isinstance(data["topics"], list)


def test_get_concepts_with_auth_returns_200(
    client: TestClient, auth_headers: dict
):
    """GET /api/v1/concepts with valid token (optional auth) returns 200 and list."""
    response = client.get("/api/v1/concepts", headers=auth_headers)
    assert response.status_code == 200
    data = response.json()
    assert isinstance(data, list)


def test_get_daily_quota_with_auth_returns_200(
    client: TestClient, auth_headers: dict
):
    """GET /api/v1/concepts/daily-quota with valid token returns 200 and quota fields."""
    response = client.get("/api/v1/concepts/daily-quota", headers=auth_headers)
    assert response.status_code == 200
    data = response.json()
    assert "limit" in data
    assert "created_today" in data
    assert "remaining_today" in data
    assert isinstance(data["limit"], int)
    assert isinstance(data["created_today"], int)
    assert isinstance(data["remaining_today"], int)
