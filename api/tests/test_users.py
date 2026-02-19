"""Users/leaderboard endpoints: list, leaderboard (no auth for read)."""
from fastapi.testclient import TestClient


def test_get_users_list_returns_200(client: TestClient):
    """GET /api/v1/users/list returns 200 and entries."""
    response = client.get("/api/v1/users/list", params={"page": 1, "page_size": 5})
    assert response.status_code == 200
    data = response.json()
    assert "entries" in data
    assert "total" in data
    assert isinstance(data["entries"], list)


def test_get_leaderboard_cards_made_returns_200(client: TestClient):
    """GET /api/v1/users/leaderboard/cards-made returns 200."""
    response = client.get(
        "/api/v1/users/leaderboard/cards-made",
        params={"page": 1, "page_size": 5},
    )
    assert response.status_code == 200
    data = response.json()
    assert "entries" in data
    assert isinstance(data["entries"], list)
