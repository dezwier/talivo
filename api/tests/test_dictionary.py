"""Dictionary endpoints: POST dictionary, POST generate-preview."""
from fastapi.testclient import TestClient

# Minimal filter_config for dictionary requests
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


def test_dictionary_generate_preview_returns_200(client: TestClient):
    """POST /api/v1/dictionary/generate-preview returns 200 and counts."""
    response = client.post(
        "/api/v1/dictionary/generate-preview",
        json={"filter_config": FILTER_CONFIG},
    )
    assert response.status_code == 200
    data = response.json()
    assert "total_affected_cards" in data
    assert "lemmas_per_language" in data
    assert isinstance(data["total_affected_cards"], int)
    assert isinstance(data["lemmas_per_language"], list)


def test_dictionary_post_returns_200(client: TestClient):
    """POST /api/v1/dictionary with filter returns 200 and concepts/lemmas."""
    response = client.post(
        "/api/v1/dictionary",
        json={
            "filter_config": FILTER_CONFIG,
            "page": 1,
            "page_size": 20,
            "sort_by": "alphabetical",
        },
    )
    assert response.status_code == 200
    data = response.json()
    assert "items" in data
    assert "total" in data
    assert isinstance(data["items"], list)
