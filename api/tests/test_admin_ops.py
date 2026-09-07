"""Admin ops snapshot and request-timing counters."""
import logging
import uuid
from unittest.mock import AsyncMock

from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.core.request_metrics import HOT_PATH_PREFIXES, reset_for_tests, snapshot
from app.core.security import create_access_token
from app.models.models import User


def _admin_headers(session: Session) -> dict:
    admin = User(
        username=f"ops_admin_{uuid.uuid4().hex[:8]}",
        email=f"ops_admin_{uuid.uuid4().hex[:8]}@example.com",
        password=User.hash_password("password123"),
        lang_native="en",
        lang_learning="",
        is_admin=True,
    )
    session.add(admin)
    session.commit()
    session.refresh(admin)
    token = create_access_token(data={"sub": str(admin.id)})
    return {"Authorization": f"Bearer {token}"}


def _hint_codes(data: dict) -> list[str]:
    return [h["code"] for h in data["hints"]]


def test_admin_ops_requires_admin(client: TestClient, auth_headers: dict):
    response = client.get("/api/v1/admin/ops", headers=auth_headers)
    assert response.status_code == 403


def test_admin_ops_returns_queue_keys(client: TestClient):
    reset_for_tests()
    with Session(engine) as session:
        headers = _admin_headers(session)
    response = client.get("/api/v1/admin/ops", headers=headers)
    assert response.status_code == 200
    data = response.json()
    assert "captured_at" in data
    assert data["queue_mode"] == "in_process"
    assert "user_waiting" in data["queues"]
    assert "admin_cron_waiting" in data["queues"]
    assert "checkedout" in data["pool"]
    assert "max_connections" in data["postgres"]
    assert data["postgres"]["topology_budget"] == 90
    assert "json_n" in data["traffic"]
    assert "assets_n" in data["traffic"]
    for prefix in HOT_PATH_PREFIXES:
        assert prefix in data["hot_paths"]
        assert "n" in data["hot_paths"][prefix]
        assert "p50_ms" in data["hot_paths"][prefix]
        assert "p95_ms" in data["hot_paths"][prefix]
        assert "max_ms" in data["hot_paths"][prefix]
    assert "ix_lemma_concept_id_language_code" in data["lemma_indexes"]
    assert "ix_lemma_language_code" in data["lemma_indexes"]
    assert data["lemma_indexes"]["ix_lemma_concept_id_language_code"] is True
    assert data["lemma_indexes"]["ix_lemma_language_code"] is True
    assert "scheduled_jobs" not in data
    assert "redis_disconnected" in _hint_codes(data)
    assert "missing_lemma_indexes" not in _hint_codes(data)
    assert "cron_failed" not in _hint_codes(data)


def test_admin_ops_queue_counts_from_redis(client: TestClient):
    redis = AsyncMock()
    redis.zcard = AsyncMock(side_effect=[3, 1])
    previous = getattr(client.app.state, "arq_redis", None)
    client.app.state.arq_redis = redis
    try:
        with Session(engine) as session:
            headers = _admin_headers(session)
        response = client.get("/api/v1/admin/ops", headers=headers)
        assert response.status_code == 200
        data = response.json()
        assert data["queue_mode"] == "redis"
        assert data["queues"]["user_waiting"] == 3
        assert data["queues"]["admin_cron_waiting"] == 1
        codes = _hint_codes(data)
        assert "scale_user_worker" in codes
        assert "admin_cron_waiting" in codes
        assert "redis_disconnected" not in codes
    finally:
        client.app.state.arq_redis = previous


def test_admin_ops_hot_path_stats_after_dictionary(client: TestClient):
    reset_for_tests()
    client.post("/api/v1/dictionary", json={})
    with Session(engine) as session:
        headers = _admin_headers(session)
    data = client.get("/api/v1/admin/ops", headers=headers).json()
    stats = data["hot_paths"]["/api/v1/dictionary"]
    assert stats["n"] >= 1
    assert stats["p50_ms"] is not None
    assert stats["p95_ms"] is not None
    assert stats["max_ms"] is not None
    assert data["traffic"]["json_n"] >= 1


def test_admin_ops_cron_history_last_runs(client: TestClient):
    from datetime import datetime, timedelta, timezone

    from app.services.admin_cron_run_service.scheduled import record_job_finish, record_job_start

    reset_for_tests()
    now = datetime.now(timezone.utc)
    record_job_start("notifications", now - timedelta(seconds=2))
    record_job_finish(
        "notifications",
        finished_at=now,
        exit_code=0,
        duration_s=1.25,
        summary="cards-due notified=0 · daily sent=1",
    )
    record_job_start("lemma_prefill", now - timedelta(seconds=5))
    record_job_finish(
        "lemma_prefill",
        finished_at=now,
        exit_code=1,
        duration_s=8.0,
    )
    with Session(engine) as session:
        headers = _admin_headers(session)
    ops = client.get("/api/v1/admin/ops", headers=headers).json()
    assert "scheduled_jobs" not in ops
    data = client.get("/api/v1/admin/ops/cron-history", headers=headers).json()
    by_id = {job["id"]: job for job in data["jobs"]}
    assert "media_mtime_backfill" not in by_id
    assert by_id["notifications"]["enabled"] is True
    assert by_id["notifications"]["status"] == "ok"
    assert by_id["notifications"]["last_exit_code"] == 0
    assert by_id["notifications"]["last_duration_s"] == 1.25
    assert by_id["notifications"]["ok_n"] == 1
    assert len(by_id["notifications"]["runs"]) == 1
    assert by_id["notifications"]["runs"][0]["summary"] == (
        "cards-due notified=0 · daily sent=1"
    )
    assert by_id["lemma_prefill"]["status"] == "failed"
    assert by_id["lemma_prefill"]["fail_n"] == 1
    assert by_id["image_prefill"]["enabled"] is False
    assert by_id["image_prefill"]["status"] == "never"


def test_admin_ops_cron_history_requires_admin(client: TestClient, auth_headers: dict):
    response = client.get("/api/v1/admin/ops/cron-history", headers=auth_headers)
    assert response.status_code == 403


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
    with caplog.at_level(logging.INFO, logger="app.core.request_id_middleware"):
        client.post("/api/v1/dictionary", json={})
    assert any("http request path=/api/v1/dictionary" in rec.getMessage() for rec in caplog.records)
    assert snapshot()["json_n"] >= 1
