"""Admin cron run endpoints."""
import time
from datetime import datetime
from unittest.mock import patch

from sqlmodel import Session

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import Concept, User
from app.services.admin_cron_run_service import reset_admin_cron_run_store_for_tests
from fastapi.testclient import TestClient


def _admin_headers(session: Session) -> dict:
    admin = User(
        username="admin_cron",
        email="admin_cron@example.com",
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


def test_admin_cron_runs_require_admin(client: TestClient, auth_headers: dict):
    response = client.post(
        "/api/v1/admin/cron-runs",
        json={"job_type": "lemma_prefill", "max_items": 5},
        headers=auth_headers,
    )
    assert response.status_code == 403


def test_admin_cron_run_start_status_logs_cancel(client: TestClient):
    reset_admin_cron_run_store_for_tests()

    with Session(engine) as session:
        headers = _admin_headers(session)
        session.add(
            Concept(
                user_id=1,
                term="Cron test card",
                created_at=datetime(2025, 1, 10, 12, 0, 0),
            )
        )
        session.commit()

    cancel_flags: dict[str, bool] = {"seen": False}

    def _fake_run(**kwargs):
        should_cancel = kwargs.get("should_cancel")
        log_line = kwargs.get("log_line")
        if log_line:
            log_line("fake prefill started")
        for _ in range(50):
            if should_cancel and should_cancel():
                cancel_flags["seen"] = True
                if log_line:
                    log_line("cancel observed")
                return 0
            time.sleep(0.05)
        return 0

    with patch("app.crons.jobs.lemma_prefill.run_prefill_job", side_effect=_fake_run):
        start = client.post(
            "/api/v1/admin/cron-runs",
            json={
                "job_type": "lemma_prefill",
                "max_items": 3,
                "from": "2025-01-01",
                "to": "2025-01-31",
            },
            headers=headers,
        )
        assert start.status_code == 200
        run = start.json()
        run_id = run["id"]
        assert run["status"] in ("pending", "running", "completed")
        assert run["matched_concept_count"] == 1

        status = client.get(f"/api/v1/admin/cron-runs/{run_id}", headers=headers)
        assert status.status_code == 200

        logs1 = client.get(
            f"/api/v1/admin/cron-runs/{run_id}/logs",
            params={"cursor": 0},
            headers=headers,
        )
        assert logs1.status_code == 200

        cancel = client.post(f"/api/v1/admin/cron-runs/{run_id}/cancel", headers=headers)
        assert cancel.status_code == 200

        deadline = time.time() + 5
        final_status = "running"
        while time.time() < deadline:
            payload = client.get(f"/api/v1/admin/cron-runs/{run_id}", headers=headers).json()
            final_status = payload["status"]
            if final_status in ("cancelled", "completed", "failed"):
                break
            time.sleep(0.1)
        assert final_status == "cancelled"
        assert cancel_flags["seen"] is True


def test_admin_cron_run_duplicate_job_type_returns_409(client: TestClient):
    reset_admin_cron_run_store_for_tests()

    with Session(engine) as session:
        headers = _admin_headers(session)

    def _slow_run(**kwargs):
        time.sleep(2)
        return 0

    with patch("app.crons.jobs.image_prefill.run_prefill_job", side_effect=_slow_run):
        first = client.post(
            "/api/v1/admin/cron-runs",
            json={"job_type": "image_prefill", "max_items": 1},
            headers=headers,
        )
        assert first.status_code == 200

        second = client.post(
            "/api/v1/admin/cron-runs",
            json={"job_type": "image_prefill", "max_items": 1},
            headers=headers,
        )
        assert second.status_code == 409


def test_admin_cron_run_image_prefill_allows_has_image_filter_and_counts_missing_only(
    client: TestClient,
    monkeypatch,
):
    reset_admin_cron_run_store_for_tests()

    with Session(engine) as session:
        headers = _admin_headers(session)
        concept_no_image = Concept(
            user_id=1,
            term="Needs image",
            created_at=datetime(2025, 2, 1, 12, 0, 0),
        )
        concept_with_image = Concept(
            user_id=1,
            term="Already has image",
            created_at=datetime(2025, 2, 2, 12, 0, 0),
        )
        session.add(concept_no_image)
        session.add(concept_with_image)
        session.commit()
        with_image_id = concept_with_image.id

    monkeypatch.setattr(
        "app.services.admin_concept_service.get_concept_ids_with_images",
        lambda: {with_image_id},
    )

    with patch("app.crons.jobs.image_prefill.run_prefill_job", return_value=0):
        response = client.post(
            "/api/v1/admin/cron-runs",
            json={
                "job_type": "image_prefill",
                "max_items": 10,
                "from": "2025-02-01",
                "to": "2025-02-28",
                "has_image": [0, 1],
            },
            headers=headers,
        )
    assert response.status_code == 200
    assert response.json()["matched_concept_count"] == 1
