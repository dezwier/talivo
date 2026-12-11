"""Admin prefill runs (the Cards tab): one admin_prefill job each on the lfd_jobs "admin" queue."""
import threading
import time
from datetime import datetime
from unittest.mock import patch

import pytest
from fastapi.testclient import TestClient
from lfd_jobs.queue import run_job
from sqlmodel import Session

from app.core.database import engine
from app.core.jobs import admin_jobs
from app.models.models import Concept, ConceptImage
from app.services.ai_model_service import LEGACY_MODEL, current_model
from app.worker import run_admin_prefill

RUNS = "/api/v1/admin/cron-runs"


def _work() -> None:
    """What `python -m app.worker --queue admin` does for one job."""
    job = admin_jobs.claim(["admin"])
    assert job is not None
    run_job(admin_jobs, run_admin_prefill, job)


def _concept(user_id: int, term: str, day: int) -> int:
    with Session(engine) as session:
        concept = Concept(user_id=user_id, term=term, created_at=datetime(2025, 2, day, 12, 0, 0))
        session.add(concept)
        session.commit()
        return concept.id


def _start(client: TestClient, headers: dict, **body) -> dict:
    response = client.post(RUNS, json={"max_items": 3, "from": "2025-02-01", "to": "2025-02-28", **body}, headers=headers)
    assert response.status_code == 200, response.text
    return response.json()


def test_admin_cron_runs_require_admin(client: TestClient, auth_headers: dict):
    response = client.post(RUNS, json={"job_type": "lemma_prefill", "max_items": 5}, headers=auth_headers)
    assert response.status_code == 403


def test_a_run_is_queued_then_run_by_the_admin_worker(client: TestClient, admin_user):
    admin, headers = admin_user
    _concept(admin.id, "Cron test card", 10)
    run = _start(client, headers, job_type="lemma_prefill")
    assert run["status"] == "pending" and run["matched_concept_count"] == 1
    assert run["admin_user_id"] == admin.id and run["cancel_requested"] is False
    job = admin_jobs.get(run["id"])
    assert job.queue == "admin" and job.kind == "admin_prefill"
    assert client.get(f"{RUNS}/{run['id']}/logs", params={"cursor": 0}, headers=headers).json() == {
        "lines": [], "cursor": 0, "status": "pending", "done": False,
    }

    def _fake_run(**kwargs):
        kwargs["log_line"]("fake prefill started")
        print("printed line")
        return 0

    with patch("app.crons.jobs.lemma_prefill.run_prefill_job", side_effect=_fake_run):
        _work()
    done = client.get(f"{RUNS}/{run['id']}", headers=headers).json()
    assert done["status"] == "completed" and done["exit_code"] == 0 and done["finished_at"]
    logs = client.get(f"{RUNS}/{run['id']}/logs", params={"cursor": 0}, headers=headers).json()
    assert logs["lines"] == ["fake prefill started", "printed line"] and logs["done"] is True
    again = client.get(f"{RUNS}/{run['id']}/logs", params={"cursor": logs["cursor"]}, headers=headers).json()
    assert again["lines"] == []
    items = client.get(RUNS, headers=headers).json()["items"]
    assert [item["id"] for item in items] == [run["id"]]


def test_a_failing_run_is_failed_with_its_error_in_the_log(client: TestClient, admin_headers: dict):
    run = _start(client, admin_headers, job_type="grammar_breakdown_prefill")
    with patch("app.crons.jobs.grammar_breakdown_prefill.job.run_prefill_job", side_effect=RuntimeError("boom")):
        _work()
    failed = client.get(f"{RUNS}/{run['id']}", headers=admin_headers).json()
    assert failed["status"] == "failed" and failed["exit_code"] == 1
    lines = client.get(f"{RUNS}/{run['id']}/logs", headers=admin_headers).json()["lines"]
    assert lines == ["ERROR: RuntimeError: boom"]


def test_one_active_run_per_job_type(client: TestClient, admin_headers: dict):
    first = _start(client, admin_headers, job_type="image_prefill")
    second = client.post(RUNS, json={"job_type": "image_prefill", "max_items": 1}, headers=admin_headers)
    assert second.status_code == 409 and f"run_id={first['id']}" in second.json()["detail"]
    _start(client, admin_headers, job_type="lemma_prefill")  # another job type may run


def test_image_prefill_counts_only_concepts_without_the_current_models_image(client: TestClient, admin_user):
    admin, headers = admin_user
    _concept(admin.id, "Needs image", 1)
    older_id = _concept(admin.id, "Has an older model's image", 2)
    current_id = _concept(admin.id, "Has the current model's image", 3)
    with Session(engine) as session:
        session.add(ConceptImage(concept_id=older_id, model=LEGACY_MODEL, asset_path="/assets/x.webp", mtime=1))
        session.add(ConceptImage(
            concept_id=current_id, model=current_model("image"), asset_path="/assets/y.webp", mtime=1,
        ))
        session.commit()
    run = _start(client, headers, job_type="image_prefill", has_image=[0, 1])
    assert run["matched_concept_count"] == 2


def test_the_worker_uses_the_concepts_matched_when_the_run_started(client: TestClient, admin_user, monkeypatch):
    admin, headers = admin_user
    no_image_id = _concept(admin.id, "Snapshot no image", 10)
    monkeypatch.setattr(
        "app.services.admin_cron_run_service.service._resolve_prefill_concept_ids",
        lambda _session, *, job_type, filters: {no_image_id},
    )
    run = _start(client, headers, job_type="image_prefill", has_image=[0])
    assert admin_jobs.get(run["id"]).payload["concept_ids"] == [no_image_id]

    seen = {}
    monkeypatch.setattr(
        "app.services.admin_cron_run_service.service._resolve_concept_ids", lambda *_a, **_k: {999}
    )
    with patch("app.crons.jobs.image_prefill.run_prefill_job", side_effect=lambda **kw: seen.update(kw) or 0):
        _work()
    assert seen["concept_ids_allowlist"] == {no_image_id}


def test_cancel_a_queued_run(client: TestClient, admin_headers: dict):
    run = _start(client, admin_headers, job_type="lemma_prefill")
    cancelled = client.post(f"{RUNS}/{run['id']}/cancel", headers=admin_headers).json()
    assert cancelled["status"] == "cancelled" and cancelled["finished_at"]
    assert client.get(f"{RUNS}/{run['id']}/logs", headers=admin_headers).json()["lines"] == ["Cancelled while queued."]
    assert admin_jobs.claim(["admin"]) is None
    _start(client, admin_headers, job_type="lemma_prefill")  # no longer blocks a new run


def test_cancel_a_running_run_then_force_it(client: TestClient, admin_headers: dict):
    run = _start(client, admin_headers, job_type="lemma_prefill")
    status = lambda: client.get(f"{RUNS}/{run['id']}", headers=admin_headers).json()  # noqa: E731
    observed = threading.Event()

    def _fake_run(**kwargs):
        for _ in range(100):
            if kwargs["should_cancel"]():
                observed.set()
                return 0
            time.sleep(0.02)
        return 0

    with patch("app.crons.jobs.lemma_prefill.run_prefill_job", side_effect=_fake_run):
        worker = threading.Thread(target=_work)
        worker.start()
        deadline = time.time() + 5
        while status()["status"] != "running" and time.time() < deadline:
            time.sleep(0.02)
        asked = client.post(f"{RUNS}/{run['id']}/cancel", headers=admin_headers).json()
        assert asked["cancel_requested"] is True
        worker.join(timeout=10)
    assert observed.is_set() and status()["status"] == "cancelled"

    # A run whose worker is gone: the second cancel ends it.
    stuck = _start(client, admin_headers, job_type="lemma_prefill")
    admin_jobs.claim(["admin"])
    assert client.post(f"{RUNS}/{stuck['id']}/cancel", headers=admin_headers).json()["status"] == "running"
    forced = client.post(f"{RUNS}/{stuck['id']}/cancel", headers=admin_headers).json()
    assert forced["status"] == "cancelled"
    assert client.get(f"{RUNS}/{stuck['id']}/logs", headers=admin_headers).json()["lines"] == [
        "Cancel requested; stopping as soon as the current step finishes.",
        "Force-cancelled from admin.",
    ]


def test_unknown_run_is_404(client: TestClient, admin_headers: dict):
    for path in ("", "/logs"):
        assert client.get(f"{RUNS}/nope{path}", headers=admin_headers).status_code == 404
    assert client.post(f"{RUNS}/nope/cancel", headers=admin_headers).status_code == 404


def test_a_run_that_cannot_be_queued_is_503(client: TestClient, admin_headers: dict, monkeypatch):
    def _down(*_a, **_k):
        raise RuntimeError("database down")

    monkeypatch.setattr(admin_jobs, "enqueue", _down)
    response = client.post(RUNS, json={"job_type": "lemma_prefill", "max_items": 5}, headers=admin_headers)
    assert response.status_code == 503


@pytest.mark.parametrize("job_type", ["lemma_prefill", "image_prefill", "grammar_breakdown_prefill"])
def test_every_job_type_runs(client: TestClient, admin_headers: dict, job_type: str):
    run = _start(client, admin_headers, job_type=job_type)
    module = {"grammar_breakdown_prefill": "grammar_breakdown_prefill.job"}.get(job_type, job_type)
    with patch(f"app.crons.jobs.{module}.run_prefill_job", return_value=0) as prefill:
        _work()
    prefill.assert_called_once()
    assert client.get(f"{RUNS}/{run['id']}", headers=admin_headers).json()["status"] == "completed"
