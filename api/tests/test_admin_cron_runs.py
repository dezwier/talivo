"""Admin cron run endpoints."""
import json
import time
from datetime import datetime
from unittest.mock import AsyncMock, patch

import pytest
from sqlmodel import Session

from app.core.database import engine
from app.core.exceptions import InfrastructureError
from app.core.security import create_access_token
from app.models.models import Concept, User
from app.services.admin_cron_run_service.service import (
    AdminCronFilterParams,
    ADMIN_CRON_QUEUE_NAME,
    execute_admin_cron_run,
    enqueue_admin_cron_run,
    reset_admin_cron_run_store_for_tests,
    start_run,
)
from fastapi.testclient import TestClient


def _admin_headers(session: Session) -> dict:
    admin = User(
        id=1,
        username="admin_cron",
        email="admin_cron@example.com",
        lang_native="en",
        lang_learning="",
        is_admin=True,
    )
    session.add(admin)
    session.commit()
    session.refresh(admin)
    token = create_access_token(data={"sub": str(admin.id)})
    return {"Authorization": f"Bearer {token}"}


def _ensure_user_one() -> None:
    with Session(engine) as session:
        if session.get(User, 1) is None:
            session.add(
                User(
                    id=1,
                    username="admin_cron_seed",
                    email="admin_cron_seed@example.com",
                    lang_native="en",
                    lang_learning="",
                    is_admin=True,
                )
            )
            session.commit()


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
    monkeypatch.setattr(
        "app.services.admin_concept_service.concept_has_on_disk_image",
        lambda concept_id: concept_id == with_image_id,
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


def test_start_run_snapshots_resolved_concept_ids_for_image_prefill(client: TestClient, monkeypatch):
    reset_admin_cron_run_store_for_tests()

    with Session(engine) as session:
        headers = _admin_headers(session)
        concept_no_image = Concept(
            user_id=1,
            term="Snapshot no image",
            created_at=datetime(2025, 2, 10, 12, 0, 0),
        )
        concept_with_image = Concept(
            user_id=1,
            term="Snapshot has image",
            created_at=datetime(2025, 2, 11, 12, 0, 0),
        )
        session.add(concept_no_image)
        session.add(concept_with_image)
        session.commit()
        with_image_id = concept_with_image.id
        no_image_id = concept_no_image.id

    monkeypatch.setattr(
        "app.services.admin_cron_run_service.service._resolve_prefill_concept_ids",
        lambda _session, *, job_type, filters: {no_image_id},
    )

    with patch("app.crons.jobs.image_prefill.run_prefill_job", return_value=0):
        response = client.post(
            "/api/v1/admin/cron-runs",
            json={
                "job_type": "image_prefill",
                "max_items": 5,
                "from": "2025-02-01",
                "to": "2025-02-28",
                "has_image": [0],
            },
            headers=headers,
        )

    assert response.status_code == 200
    run_id = response.json()["id"]
    from app.services.admin_cron_run_service.service import get_run

    stored = get_run(run_id)
    assert stored is not None
    filters_payload = stored.get("filters") or json.loads(stored["filters_json"])
    assert filters_payload["resolved_concept_ids"] == [no_image_id]
    assert with_image_id not in filters_payload["resolved_concept_ids"]


def test_execute_admin_cron_run_uses_snapshotted_concept_ids(client: TestClient, monkeypatch):
    reset_admin_cron_run_store_for_tests()
    _ensure_user_one()
    from app.services.admin_cron_run_service.service import _get_store, execute_admin_cron_run

    store = _get_store()
    run_id = "snapshot-image-run"
    allowed = {101, 102}
    store.create_run(
        {
            "id": run_id,
            "job_type": "image_prefill",
            "status": "pending",
            "max_items": 3,
            "matched_concept_count": len(allowed),
            "admin_user_id": 1,
            "exit_code": None,
            "stats_json": None,
            "filters_json": json.dumps(
                {
                    "from_s": "2025-01-01",
                    "to_s": "2025-01-31",
                    "resolved_concept_ids": sorted(allowed),
                }
            ),
            "cancel_requested": False,
            "started_at": datetime(2025, 1, 1, tzinfo=__import__("datetime").timezone.utc),
            "finished_at": None,
        }
    )

    seen_allowlist: dict[str, set[int] | None] = {"value": None}

    def _fake_run_prefill_job(**kwargs):
        seen_allowlist["value"] = kwargs.get("concept_ids")
        return 0

    monkeypatch.setattr(
        "app.services.admin_cron_run_service.service._resolve_concept_ids",
        lambda *_args, **_kwargs: {999},
    )

    with patch(
        "app.services.admin_cron_run_service.service._run_prefill_job",
        side_effect=_fake_run_prefill_job,
    ):
        execute_admin_cron_run(run_id)

    assert seen_allowlist["value"] == allowed


def _no_filters() -> AdminCronFilterParams:
    return AdminCronFilterParams(
        from_s="2025-01-01",
        to_s="2025-01-31",
        entry_kinds=None,
        cefr_levels=None,
        word_types=None,
        language_codes=None,
        user_id=None,
        term_contains=None,
        description_contains=None,
        topic_ids=None,
        has_image=None,
        topic_visibility=None,
    )


@pytest.mark.asyncio
@pytest.mark.parametrize("job_type", ["lemma_prefill", "image_prefill"])
async def test_enqueue_admin_cron_run_uses_admin_queue(job_type):
    from app.core.jobs import admin_jobs

    job_id = await enqueue_admin_cron_run("run-123", job_type=job_type)
    job = admin_jobs.get(job_id)
    assert job.queue == ADMIN_CRON_QUEUE_NAME == "admin"
    assert job.kind == "admin_prefill" and job.payload["args"] == {"run_id": "run-123"}


@pytest.mark.asyncio
async def test_start_run_enqueues_in_production(monkeypatch):
    from app.core.jobs import admin_jobs

    reset_admin_cron_run_store_for_tests()
    _ensure_user_one()
    monkeypatch.setenv("ENVIRONMENT", "production")

    with Session(engine) as session, patch(
        "app.services.admin_cron_run_service.service._dispatch_admin_cron_run_in_thread"
    ) as dispatch_thread:
        row = await start_run(
            session,
            job_type="lemma_prefill",
            max_items=5,
            filters=_no_filters(),
            admin_user_id=1,
        )

    assert row["status"] == "pending"
    dispatch_thread.assert_not_called()
    job = admin_jobs.claim(["admin"])
    assert job is not None and job.payload["args"]["run_id"] == row["id"]


@pytest.mark.asyncio
async def test_start_run_fails_the_run_when_it_cannot_be_queued(monkeypatch):
    reset_admin_cron_run_store_for_tests()
    _ensure_user_one()
    monkeypatch.setenv("ENVIRONMENT", "production")
    monkeypatch.setattr(
        "app.services.admin_cron_run_service.service.enqueue_admin_cron_run",
        AsyncMock(side_effect=RuntimeError("database down")),
    )

    with Session(engine) as session:
        with pytest.raises(InfrastructureError):
            await start_run(
                session,
                job_type="lemma_prefill",
                max_items=5,
                filters=_no_filters(),
                admin_user_id=1,
            )
    from app.services.admin_cron_run_service.service import list_runs

    assert list_runs(limit=1)[0]["status"] == "failed"


def test_sql_run_store_round_trip():
    from datetime import timezone

    from app.services.admin_cron_run_service.store import _SqlRunStore

    store = _SqlRunStore(engine)
    started = datetime(2026, 12, 6, 9, 0, tzinfo=timezone.utc)
    store.create_run({
        "id": "sql-run", "job_type": "image_prefill", "status": "pending", "max_items": 3,
        "filters_json": json.dumps({"from_s": None}), "cancel_requested": False,
        "started_at": datetime.now(timezone.utc), "finished_at": None,
    })
    assert store.get_active_run_id("image_prefill") == "sql-run"
    store.append_log("sql-run", "one")
    store.append_log("sql-run", "two")
    assert store.get_logs("sql-run", 0) == (["one", "two"], 2)
    assert store.get_logs("sql-run", 1) == (["two"], 2)
    store.request_cancel("sql-run")
    assert store.is_cancel_requested("sql-run")
    store.update_run("sql-run", status="cancelled", exit_code=0, finished_at=started)
    run = store.get_run("sql-run")
    assert run["status"] == "cancelled" and run["exit_code"] == 0 and run["max_items"] == 3
    assert run["finished_at"] == started and run["filters"] == {"from_s": None}
    assert store.get_active_run_id("image_prefill") is None
    assert [r["id"] for r in store.list_runs(limit=5)] == ["sql-run"]


def test_execute_admin_cron_run_from_store():
    reset_admin_cron_run_store_for_tests()
    _ensure_user_one()
    from app.services.admin_cron_run_service.service import _get_store

    store = _get_store()
    run_id = "test-run-exec"
    filters = AdminCronFilterParams(
        from_s="2025-01-01",
        to_s="2025-01-31",
        entry_kinds=None,
        cefr_levels=None,
        word_types=None,
        language_codes=None,
        user_id=None,
        term_contains=None,
        description_contains=None,
        topic_ids=None,
        has_image=None,
        topic_visibility=None,
    )
    store.create_run(
        {
            "id": run_id,
            "job_type": "lemma_prefill",
            "status": "pending",
            "max_items": 2,
            "matched_concept_count": 0,
            "admin_user_id": 1,
            "exit_code": None,
            "stats_json": None,
            "filters_json": __import__("json").dumps(filters.__dict__),
            "cancel_requested": False,
            "started_at": datetime(2025, 1, 1, tzinfo=__import__("datetime").timezone.utc),
            "finished_at": None,
        }
    )

    with patch("app.crons.jobs.lemma_prefill.run_prefill_job", return_value=0) as run_job:
        execute_admin_cron_run(run_id)

    run_job.assert_called_once()
    finished = store.get_run(run_id)
    assert finished is not None
    assert finished["status"] == "completed"


def test_list_runs_includes_active_run_outside_recent_limit():
    reset_admin_cron_run_store_for_tests()
    _ensure_user_one()
    from datetime import timedelta, timezone

    from app.services.admin_cron_run_service.service import _get_store, list_runs

    store = _get_store()
    active_id = "active-lemma-run"
    store.create_run(
        {
            "id": active_id,
            "job_type": "lemma_prefill",
            "status": "running",
            "max_items": 10,
            "matched_concept_count": 3,
            "admin_user_id": 1,
            "exit_code": None,
            "stats_json": None,
            "filters_json": "{}",
            "cancel_requested": False,
            "started_at": datetime(2025, 1, 1, tzinfo=timezone.utc),
            "finished_at": None,
        }
    )
    store.set_active_run("lemma_prefill", active_id)

    for index in range(35):
        started_at = datetime(2025, 3, 1, tzinfo=timezone.utc) + timedelta(days=index)
        store.create_run(
            {
                "id": f"completed-{index}",
                "job_type": "lemma_prefill",
                "status": "completed",
                "max_items": 1,
                "matched_concept_count": 0,
                "admin_user_id": 1,
                "exit_code": 0,
                "stats_json": None,
                "filters_json": "{}",
                "cancel_requested": False,
                "started_at": started_at,
                "finished_at": started_at + timedelta(hours=1),
            }
        )

    rows = list_runs(limit=30)
    ids = {row["id"] for row in rows}
    assert active_id in ids
    assert any(row["status"] == "running" for row in rows)


def test_request_cancel_pending_run_marks_cancelled_immediately():
    reset_admin_cron_run_store_for_tests()
    _ensure_user_one()
    from datetime import timezone

    from app.services.admin_cron_run_service.service import _get_store, request_cancel

    store = _get_store()
    run_id = "pending-lemma-run"
    store.create_run(
        {
            "id": run_id,
            "job_type": "lemma_prefill",
            "status": "pending",
            "max_items": 10,
            "matched_concept_count": 1,
            "admin_user_id": 1,
            "exit_code": None,
            "stats_json": None,
            "filters_json": "{}",
            "cancel_requested": False,
            "started_at": datetime(2025, 1, 1, tzinfo=timezone.utc),
            "finished_at": None,
        }
    )
    store.set_active_run("lemma_prefill", run_id)

    updated = request_cancel(run_id)
    assert updated["status"] == "cancelled"
    assert updated["finished_at"] is not None
    assert store.get_active_run_id("lemma_prefill") is None
    logs, _ = store.get_logs(run_id, 0)
    assert logs == ["Cancelled while queued."]
    reset_admin_cron_run_store_for_tests()
    import threading
    from datetime import timezone

    from app.services.admin_cron_run_service.service import _get_store, execute_admin_cron_run

    store = _get_store()
    filters = AdminCronFilterParams(
        from_s="2025-01-01",
        to_s="2025-01-31",
        entry_kinds=None,
        cefr_levels=None,
        word_types=None,
        language_codes=None,
        user_id=None,
        term_contains=None,
        description_contains=None,
        topic_ids=None,
        has_image=None,
        topic_visibility=None,
    )
    filters_json = __import__("json").dumps(filters.__dict__)
    release_image = threading.Event()
    lemma_started = threading.Event()

    def _slow_image(**kwargs):
        log_line = kwargs.get("log_line")
        if log_line:
            log_line("IMAGE-ONLY-LINE")
        release_image.wait(timeout=2)
        return 0

    def _slow_lemma(**kwargs):
        lemma_started.set()
        log_line = kwargs.get("log_line")
        if log_line:
            log_line("LEMMA-ONLY-LINE")
        return 0

    for run_id, job_type in (("image-run", "image_prefill"), ("lemma-run", "lemma_prefill")):
        store.create_run(
            {
                "id": run_id,
                "job_type": job_type,
                "status": "pending",
                "max_items": 1,
                "matched_concept_count": 0,
                "admin_user_id": 1,
                "exit_code": None,
                "stats_json": None,
                "filters_json": filters_json,
                "cancel_requested": False,
                "started_at": datetime(2025, 1, 1, tzinfo=timezone.utc),
                "finished_at": None,
            }
        )

    with patch("app.crons.jobs.image_prefill.run_prefill_job", side_effect=_slow_image), patch(
        "app.crons.jobs.lemma_prefill.run_prefill_job", side_effect=_slow_lemma
    ):
        threads = [
            threading.Thread(target=execute_admin_cron_run, args=(run_id,))
            for run_id in ("image-run", "lemma-run")
        ]
        for thread in threads:
            thread.start()

        deadline = time.time() + 2
        while time.time() < deadline:
            image_logs, _ = store.get_logs("image-run", 0)
            if image_logs:
                break
            time.sleep(0.01)

        assert not lemma_started.is_set()
        release_image.set()
        for thread in threads:
            thread.join(timeout=10)

    image_logs, _ = store.get_logs("image-run", 0)
    lemma_logs, _ = store.get_logs("lemma-run", 0)
    assert image_logs == ["IMAGE-ONLY-LINE"]
    assert lemma_logs == ["LEMMA-ONLY-LINE"]
