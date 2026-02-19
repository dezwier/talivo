"""Lemma endpoints: GET list, GET by concept id, GET by id."""
from fastapi.testclient import TestClient


def test_get_lemmas_returns_200(client: TestClient):
    """GET /api/v1/lemmas returns 200 and list."""
    response = client.get("/api/v1/lemmas")
    assert response.status_code == 200
    data = response.json()
    assert isinstance(data, list)


def test_get_lemmas_with_filters_returns_200(client: TestClient):
    """GET /api/v1/lemmas?language_code=en returns 200."""
    response = client.get("/api/v1/lemmas", params={"language_code": "en"})
    assert response.status_code == 200
    assert isinstance(response.json(), list)


def test_get_lemmas_by_concept_id_not_found_returns_404(client: TestClient, auth_headers: dict):
    """GET /api/v1/lemmas/concept/999999 returns 404 when concept does not exist."""
    response = client.get(
        "/api/v1/lemmas/concept/999999",
        headers=auth_headers,
    )
    assert response.status_code == 404


def test_get_lemma_by_id_not_found_returns_404(client: TestClient):
    """GET /api/v1/lemmas/999999 returns 404."""
    response = client.get("/api/v1/lemmas/999999")
    assert response.status_code == 404
