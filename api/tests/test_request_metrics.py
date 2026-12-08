"""Request-timing counters (health and hot-path logging)."""
import logging

from fastapi.testclient import TestClient

from app.services.ops_status_service import request_metrics


def reset_for_tests() -> None:
    """Zero the request counters between tests."""
    request_metrics.reset()


def test_health_includes_request_counters(client: TestClient):
    reset_for_tests()
    before = client.get("/health").json()
    assert before["status"] == "healthy"
    assert before["json_n"] == 0
    assert before["assets_n"] == 0
    client.get("/api/v1/config/limits")
    after = client.get("/health").json()
    assert after["json_n"] >= 1
    assert after["assets_n"] == 0


def test_hot_path_request_is_logged(client: TestClient, caplog):
    reset_for_tests()
    with caplog.at_level(logging.INFO, logger="lfd_api.requests"):
        client.post("/api/v1/dictionary", json={})
    assert any("http request path=/api/v1/dictionary" in rec.getMessage() for rec in caplog.records)
    assert request_metrics.snapshot()["json_n"] >= 1
