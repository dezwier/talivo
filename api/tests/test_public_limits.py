"""Public tier limits endpoint."""
from fastapi.testclient import TestClient

from app.services.platform_config import PlatformConfigKey, get_int


def test_public_limits_returns_platform_config_defaults(client: TestClient):
    response = client.get("/api/v1/config/limits")
    assert response.status_code == 200
    data = response.json()
    assert data["free"]["daily_limit_concepts"] == get_int(
        PlatformConfigKey.DAILY_LIMIT_FREE
    )
    assert data["free"]["topic_islands_limit"] == get_int(
        PlatformConfigKey.TOPIC_ISLANDS_LIMIT_FREE
    )
    assert data["subscriber"]["weekly_export_limit"] is None
    assert data["subscriber"]["topic_islands_limit"] is None
