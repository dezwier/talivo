"""Per-route rate-limit buckets stay independent."""

from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.core.rate_limit import RateLimitMiddleware, reset_rate_limiter_for_tests


def _client() -> TestClient:
    reset_rate_limiter_for_tests()
    app = FastAPI()
    app.add_middleware(RateLimitMiddleware, default_limit=300, default_window=60)

    @app.get("/api/v1/dictionary")
    def dictionary():
        return {"ok": True}

    @app.post("/api/v1/feedback")
    def feedback():
        return {"ok": True}

    @app.get("/api/v1/grammar-breakdown/{lemma_id}")
    def grammar_breakdown(lemma_id: int):
        return {"ok": True}

    @app.post("/api/v1/concept-image/generate-captions")
    def generate_captions():
        return {"ok": True}

    @app.get("/api/v1/concepts/{concept_id}/card-setup-status")
    def card_setup(concept_id: int):
        return {"ok": True}

    return TestClient(app)


def test_dictionary_traffic_does_not_exhaust_stricter_routes():
    """Card-setup polls and dictionary reads must not 429 grammar or feedback."""
    client = _client()

    for _ in range(60):
        response = client.get("/api/v1/concepts/1/card-setup-status")
        assert response.status_code == 200

    for _ in range(15):
        response = client.get("/api/v1/dictionary")
        assert response.status_code == 200

    feedback = client.post("/api/v1/feedback")
    grammar = client.get("/api/v1/grammar-breakdown/7")
    assert feedback.status_code == 200
    assert grammar.status_code == 200


def test_feedback_limit_does_not_block_other_routes():
    client = _client()

    for _ in range(12):
        assert client.post("/api/v1/feedback").status_code == 200
    blocked = client.post("/api/v1/feedback")
    assert blocked.status_code == 429

    assert client.get("/api/v1/dictionary").status_code == 200
    assert client.get("/api/v1/grammar-breakdown/7").status_code == 200


def test_batch_caption_route_uses_its_own_limit():
    """`generate-captions` must not inherit the shorter `generate` prefix (200/min)."""
    client = _client()

    for _ in range(30):
        assert client.post("/api/v1/concept-image/generate-captions").status_code == 200
    blocked = client.post("/api/v1/concept-image/generate-captions")
    assert blocked.status_code == 429

    assert client.get("/api/v1/dictionary").status_code == 200
