"""Lemma endpoints: GET list, GET by concept id, GET by id."""
from fastapi.testclient import TestClient
from app.api.v1.endpoints import lemma_generation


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


def test_generate_ipa_from_phrase_returns_200(client: TestClient, monkeypatch):
    """POST /api/v1/lemma/generate-ipa returns generated IPA."""
    def _mock_call_gemini_api(prompt: str, system_instruction=None):
        _ = prompt, system_instruction
        return (
            {"ipa": "/ha.lo/"},
            {
                "prompt_tokens": 10,
                "output_tokens": 5,
                "total_tokens": 15,
                "cost_usd": 0.0001,
                "cost_breakdown_usd": {
                    "input_fresh_usd": 0.00005,
                    "cache_read_usd": 0.0,
                    "output_visible_usd": 0.00005,
                    "thoughts_usd": 0.0,
                    "total_usd": 0.0001,
                },
                "model_name": "mock-model",
                "cached_content_token_count": 0,
                "cache_tokens_details": [],
                "thoughts_token_count": 0,
            },
        )

    monkeypatch.setattr(lemma_generation, "call_gemini_api", _mock_call_gemini_api)

    response = client.post(
        "/api/v1/lemma/generate-ipa",
        json={"phrase": "hallo", "target_language": "en"},
    )
    assert response.status_code == 200
    data = response.json()
    assert data["ipa"] == "/ha.lo/"


def test_generate_ipa_from_phrase_empty_returns_400(client: TestClient):
    """POST /api/v1/lemma/generate-ipa with whitespace phrase returns 400."""
    response = client.post(
        "/api/v1/lemma/generate-ipa",
        json={"phrase": "   ", "target_language": "en"},
    )
    assert response.status_code == 400


def test_generate_description_from_phrase_returns_200(client: TestClient, monkeypatch):
    """POST /api/v1/lemma/generate-description returns generated description."""
    def _mock_call_gemini_api(prompt: str, system_instruction=None):
        _ = prompt, system_instruction
        return (
            {"description": "This phrase uses standard declarative word order."},
            {
                "prompt_tokens": 12,
                "output_tokens": 6,
                "total_tokens": 18,
                "cost_usd": 0.0001,
                "cost_breakdown_usd": {
                    "input_fresh_usd": 0.00005,
                    "cache_read_usd": 0.0,
                    "output_visible_usd": 0.00005,
                    "thoughts_usd": 0.0,
                    "total_usd": 0.0001,
                },
                "model_name": "mock-model",
                "cached_content_token_count": 0,
                "cache_tokens_details": [],
                "thoughts_token_count": 0,
            },
        )

    monkeypatch.setattr(lemma_generation, "call_gemini_api", _mock_call_gemini_api)

    response = client.post(
        "/api/v1/lemma/generate-description",
        json={"phrase": "hallo", "target_language": "en"},
    )
    assert response.status_code == 200
    data = response.json()
    assert "word order" in data["description"]


def test_generate_description_from_phrase_empty_returns_400(client: TestClient):
    """POST /api/v1/lemma/generate-description with whitespace phrase returns 400."""
    response = client.post(
        "/api/v1/lemma/generate-description",
        json={"phrase": "   ", "target_language": "en"},
    )
    assert response.status_code == 400
