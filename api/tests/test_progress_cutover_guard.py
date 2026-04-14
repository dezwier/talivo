"""Guards for script-level progress cutover."""
from pathlib import Path

from fastapi.testclient import TestClient


def _read(path: str) -> str:
    return Path(path).read_text(encoding="utf-8")


def test_lesson_runtime_has_no_legacy_user_lemma_dependencies():
    """Lesson runtime files must not reference legacy user_lemma runtime linkage."""
    files = [
        "app/services/lesson_generation_service.py",
        "app/services/lesson_completion_service.py",
        "app/api/v1/endpoints/lessons.py",
    ]
    for file_path in files:
        content = _read(file_path)
        assert "Exercise.user_lemma_id" not in content
        assert "from app.models.user_lemma import UserLemma" not in content


def test_dictionary_payload_omits_progress_fields(client: TestClient):
    """Dictionary cards should not expose progress fields."""
    response = client.post(
        "/api/v1/dictionary",
        json={
            "filter_config": {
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
            },
            "page": 1,
            "page_size": 20,
            "sort_by": "alphabetical",
        },
    )
    assert response.status_code == 200
    data = response.json()
    items = data.get("items", [])
    if not items:
        return
    lemmas = items[0].get("lemmas", [])
    if not lemmas:
        return
    first = lemmas[0]
    assert "user_lemma_id" not in first
    assert "leitner_bin" not in first
    assert "last_review_time" not in first
    assert "next_review_at" not in first
