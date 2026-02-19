"""Notifications endpoints: GET list (auth), PATCH read (auth)."""
from fastapi.testclient import TestClient


def test_get_notifications_requires_auth(client: TestClient):
    """GET /api/v1/notifications without token returns 401 or 403."""
    response = client.get("/api/v1/notifications")
    assert response.status_code in (401, 403)


def test_get_notifications_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """GET /api/v1/notifications with auth returns 200 and list."""
    response = client.get("/api/v1/notifications", headers=auth_headers)
    assert response.status_code == 200
    data = response.json()
    assert "notifications" in data
    assert isinstance(data["notifications"], list)


def test_mark_notification_read_not_found_returns_404(
    client: TestClient, auth_headers: dict
):
    """PATCH /api/v1/notifications/999999/read returns 404."""
    response = client.patch(
        "/api/v1/notifications/999999/read",
        headers=auth_headers,
    )
    assert response.status_code == 404
