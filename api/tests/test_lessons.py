"""Lessons endpoints: recompute-srs, generate (auth)."""
from fastapi.testclient import TestClient

FILTER_CONFIG = {
    "user_id": None,
    "visible_languages": "en",
    "topic_ids": None,
    "include_without_topic": True,
    "has_images": None,
    "has_audio": None,
    "is_complete": None,
    "search": None,
    "leitner_bins": None,
    "learning_status": None,
    "only_own_concepts": None,
}


def test_recompute_srs_requires_auth(client: TestClient):
    """POST /api/v1/lessons/recompute-srs without token returns 401 or 403."""
    response = client.post("/api/v1/lessons/recompute-srs")
    assert response.status_code in (401, 403)


def test_recompute_srs_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """POST /api/v1/lessons/recompute-srs with auth returns 200."""
    response = client.post(
        "/api/v1/lessons/recompute-srs",
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "updated_count" in data or "message" in data or "detail" in data or data == {}


def test_lesson_generate_requires_auth(client: TestClient):
    """POST /api/v1/lessons/generate without token returns 401 or 403."""
    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": FILTER_CONFIG,
            "language": "en",
            "native_language": None,
            "max_n": 5,
            "include_with_user_lemma": False,
            "include_without_user_lemma": True,
        },
    )
    assert response.status_code in (401, 403)


def test_lesson_generate_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """POST /api/v1/lessons/generate with auth returns 200 and concepts list."""
    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": FILTER_CONFIG,
            "language": "en",
            "native_language": None,
            "max_n": 5,
            "include_with_user_lemma": False,
            "include_without_user_lemma": True,
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "concepts" in data or "concept_ids" in data or isinstance(data, list)
