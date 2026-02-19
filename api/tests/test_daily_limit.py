"""Daily concept creation limit: daily-quota endpoint and 403 when over limit."""
import pytest
from fastapi.testclient import TestClient

from app.core.config import settings


def test_get_daily_quota_returns_remaining(client: TestClient, auth_headers: dict):
    """GET /api/v1/concepts/daily-quota returns limit and remaining_today."""
    response = client.get("/api/v1/concepts/daily-quota", headers=auth_headers)
    assert response.status_code == 200
    data = response.json()
    assert data["limit"] == settings.daily_limit_free  # test user is not subscriber
    assert data["created_today"] >= 0
    assert data["remaining_today"] == data["limit"] - data["created_today"]


def test_create_concept_over_daily_limit_returns_403(
    client: TestClient, auth_headers: dict
):
    """After creating daily_limit_free concepts, next create returns 403."""
    limit = settings.daily_limit_free
    # Create exactly `limit` concepts
    for i in range(limit):
        resp = client.post(
            "/api/v1/concepts/generate-only",
            json={"term": f"Concept {i}", "description": None, "topic_ids": None},
            headers=auth_headers,
        )
        assert resp.status_code == 201, f"Create {i} failed: {resp.json()}"
    # Next create should be 403
    resp = client.post(
        "/api/v1/concepts/generate-only",
        json={"term": "Over limit", "description": None, "topic_ids": None},
        headers=auth_headers,
    )
    assert resp.status_code == 403
    data = resp.json()
    assert "detail" in data
    assert "Daily limit" in str(data["detail"]) or "limit" in str(data["detail"]).lower()
