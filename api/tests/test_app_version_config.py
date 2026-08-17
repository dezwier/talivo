"""Public app-version force-update config."""
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.services.platform_config import (
    PlatformConfigKey,
    apply_patch,
    reset_cache_for_tests,
)
from tests.test_platform_config import _admin_headers


def test_app_version_config_defaults(client: TestClient):
    reset_cache_for_tests()
    response = client.get("/api/v1/config/app-version")
    assert response.status_code == 200
    data = response.json()
    assert data["min_app_version"] == "1.3.0"
    assert data["latest_app_version"] == "1.3.0"
    assert data["ios_store_url"].endswith("id6760356077")
    assert "ai.learnfromdata.talivo" in data["android_store_url"]


def test_app_version_config_uses_platform_overrides(client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        _, admin_id = _admin_headers(session)
        apply_patch(
            session,
            {
                PlatformConfigKey.MIN_APP_VERSION.value: "1.4.0",
                PlatformConfigKey.LATEST_APP_VERSION.value: "1.4.1",
            },
            admin_user_id=admin_id,
        )
    reset_cache_for_tests()
    try:
        data = client.get("/api/v1/config/app-version").json()
        assert data["min_app_version"] == "1.4.0"
        assert data["latest_app_version"] == "1.4.1"
    finally:
        with Session(engine) as session:
            apply_patch(
                session,
                {
                    PlatformConfigKey.MIN_APP_VERSION.value: None,
                    PlatformConfigKey.LATEST_APP_VERSION.value: None,
                },
                admin_user_id=admin_id,
            )
        reset_cache_for_tests()


def test_app_version_config_rejects_invalid_version(client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        headers, _ = _admin_headers(session)
    response = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={"updates": {PlatformConfigKey.MIN_APP_VERSION.value: "latest"}},
    )
    assert response.status_code == 400
