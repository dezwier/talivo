"""Last-run persistence and status classification for YAML-scheduled crons."""
from datetime import datetime, timedelta, timezone
from unittest.mock import patch

from app.crons.config import CronJobDef
from app.crons import runner
from app.services.scheduled_cron_status_service import (
    classify_job_status,
    load_last_runs,
    record_job_finish,
    record_job_start,
    scheduled_job_hints,
)


def test_classify_ok_when_started_after_last_due():
    now = datetime(2026, 8, 15, 8, 20, tzinfo=timezone.utc)
    status = classify_job_status(
        enabled=True,
        schedule="*/15 * * * *",
        last_started_at=datetime(2026, 8, 15, 8, 16, tzinfo=timezone.utc),
        last_finished_at=datetime(2026, 8, 15, 8, 16, 2, tzinfo=timezone.utc),
        last_exit_code=0,
        now=now,
    )
    assert status == "ok"


def test_classify_overdue_after_grace_when_last_start_missed_due():
    now = datetime(2026, 8, 15, 8, 42, tzinfo=timezone.utc)
    status = classify_job_status(
        enabled=True,
        schedule="*/15 * * * *",
        last_started_at=datetime(2026, 8, 15, 8, 16, tzinfo=timezone.utc),
        last_finished_at=datetime(2026, 8, 15, 8, 16, 2, tzinfo=timezone.utc),
        last_exit_code=0,
        now=now,
    )
    assert status == "overdue"


def test_classify_never_inside_grace_when_no_run_yet():
    now = datetime(2026, 8, 15, 8, 18, tzinfo=timezone.utc)
    status = classify_job_status(
        enabled=True,
        schedule="*/15 * * * *",
        last_started_at=None,
        last_finished_at=None,
        last_exit_code=None,
        now=now,
    )
    assert status == "never"


def test_classify_never_after_grace_when_no_run_yet():
    now = datetime(2026, 8, 15, 8, 42, tzinfo=timezone.utc)
    status = classify_job_status(
        enabled=True,
        schedule="*/15 * * * *",
        last_started_at=None,
        last_finished_at=None,
        last_exit_code=None,
        now=now,
    )
    assert status == "never"


def test_classify_disabled_even_when_stale():
    now = datetime(2026, 8, 15, 12, 0, tzinfo=timezone.utc)
    status = classify_job_status(
        enabled=False,
        schedule="0 3 * * *",
        last_started_at=datetime(2026, 8, 1, 3, 0, tzinfo=timezone.utc),
        last_finished_at=datetime(2026, 8, 1, 3, 1, tzinfo=timezone.utc),
        last_exit_code=0,
        now=now,
    )
    assert status == "disabled"


def test_classify_failed_on_nonzero_exit():
    now = datetime(2026, 8, 15, 8, 20, tzinfo=timezone.utc)
    status = classify_job_status(
        enabled=True,
        schedule="*/15 * * * *",
        last_started_at=datetime(2026, 8, 15, 8, 16, tzinfo=timezone.utc),
        last_finished_at=datetime(2026, 8, 15, 8, 16, 4, tzinfo=timezone.utc),
        last_exit_code=1,
        now=now,
    )
    assert status == "failed"


def test_classify_running_when_unfinished_and_recent():
    now = datetime(2026, 8, 15, 8, 20, tzinfo=timezone.utc)
    status = classify_job_status(
        enabled=True,
        schedule="*/15 * * * *",
        last_started_at=datetime(2026, 8, 15, 8, 19, tzinfo=timezone.utc),
        last_finished_at=None,
        last_exit_code=None,
        now=now,
    )
    assert status == "running"


def test_classify_hung_unfinished_start_as_failed():
    now = datetime(2026, 8, 15, 12, 0, tzinfo=timezone.utc)
    status = classify_job_status(
        enabled=True,
        schedule="*/15 * * * *",
        last_started_at=now - timedelta(hours=7),
        last_finished_at=None,
        last_exit_code=None,
        now=now,
    )
    assert status == "failed"


def test_scheduled_job_hints_for_overdue_and_failed():
    hints = scheduled_job_hints(
        [
            {"id": "notifications", "status": "overdue"},
            {"id": "lemma_prefill", "status": "failed"},
            {"id": "trophies", "status": "ok"},
        ]
    )
    codes = [h["code"] for h in hints]
    assert codes == ["cron_overdue", "cron_failed"]
    assert "notifications" in hints[0]["message"]
    assert "lemma_prefill" in hints[1]["message"]


def test_run_single_job_records_success(monkeypatch):
    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", lambda _params: 0)
    job = CronJobDef(id="notifications", enabled=True, schedule="*/15 * * * *")
    assert runner.run_single_job(job) == 0
    row = load_last_runs()["notifications"]
    assert row.last_exit_code == 0
    assert row.last_ok_at is not None
    assert row.last_finished_at is not None
    assert row.last_duration_s is not None


def test_run_single_job_records_exception(monkeypatch):
    def _boom(_params):
        raise RuntimeError("boom")

    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", _boom)
    job = CronJobDef(id="notifications", enabled=True, schedule="*/15 * * * *")
    assert runner.run_single_job(job) == 1
    row = load_last_runs()["notifications"]
    assert row.last_exit_code == 1
    assert row.last_ok_at is None


def test_record_start_then_finish_upserts_same_row():
    started = datetime(2026, 8, 15, 0, 15, tzinfo=timezone.utc)
    finished = started + timedelta(seconds=3)
    record_job_start("lemma_prefill", started)
    record_job_finish("lemma_prefill", finished_at=finished, exit_code=0, duration_s=3.21)
    rows = load_last_runs()
    assert set(rows) == {"lemma_prefill"}
    row = rows["lemma_prefill"]
    assert row.last_exit_code == 0
    assert row.last_duration_s == 3.21
    assert row.last_ok_at is not None


def test_run_single_job_unknown_id_records_failure():
    job = CronJobDef(id="not_a_real_job", enabled=True, schedule="*/15 * * * *")
    with patch.dict(runner._JOB_HANDLERS, {}, clear=False):
        assert runner.run_single_job(job) == 1
    row = load_last_runs()["not_a_real_job"]
    assert row.last_exit_code == 1
