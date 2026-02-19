"""Languages endpoint: GET /languages (no auth)."""
from fastapi.testclient import TestClient


def test_get_languages_returns_200_and_list(client: TestClient):
    """GET /api/v1/languages returns 200 and list of languages."""
    response = client.get("/api/v1/languages")
    assert response.status_code == 200
    data = response.json()
    assert "languages" in data
    assert isinstance(data["languages"], list)
    # Seeded in conftest
    codes = [lang["code"] for lang in data["languages"]]
    assert "en" in codes
