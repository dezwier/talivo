"""Concepts endpoints: list, get by id, by-term, count, delete (auth)."""
from fastapi.testclient import TestClient


def test_get_concepts_returns_200(client: TestClient):
    """GET /api/v1/concepts returns 200 and list."""
    response = client.get("/api/v1/concepts")
    assert response.status_code == 200
    assert isinstance(response.json(), list)


def test_get_concept_by_term_returns_200(client: TestClient):
    """GET /api/v1/concepts/by-term?term=foo returns 200 and list."""
    response = client.get("/api/v1/concepts/by-term", params={"term": "nonexistent"})
    assert response.status_code == 200
    data = response.json()
    assert isinstance(data, list)


def test_get_concept_count_total_returns_200(client: TestClient):
    """GET /api/v1/concepts/count/total returns 200 and count."""
    response = client.get("/api/v1/concepts/count/total")
    assert response.status_code == 200
    data = response.json()
    assert "count" in data
    assert isinstance(data["count"], int)


def test_get_concept_by_id_not_found_returns_404(client: TestClient):
    """GET /api/v1/concepts/999999 returns 404."""
    response = client.get("/api/v1/concepts/999999")
    assert response.status_code == 404


def test_delete_concept_requires_auth(client: TestClient):
    """DELETE /api/v1/concepts/1 without token returns 401 or 403."""
    response = client.delete("/api/v1/concepts/1")
    assert response.status_code in (401, 403)


def test_delete_concept_not_found_returns_404(client: TestClient, auth_headers: dict):
    """DELETE /api/v1/concepts/999999 with auth returns 404."""
    response = client.delete("/api/v1/concepts/999999", headers=auth_headers)
    assert response.status_code == 404
