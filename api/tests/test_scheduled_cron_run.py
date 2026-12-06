"""History persistence for YAML-scheduled crons."""
from datetime import datetime, timedelta, timezone
from unittest.mock import patch

from app.api.v1.endpoints.admin_lfd import ScheduledRuns
from app.crons import runner
from app.crons.config import CronJobDef
from app.services.admin_cron_run_service.scheduled import (
    prune_older_than,
    record_job_finish,
    record_job_start,
)


def _runs(job_id: str) -> list[dict]:
    """The runs as the shared admin's Ops page reads them (newest first)."""
    return ScheduledRuns().recent(job_id=job_id)


def test_run_single_job_records_success(monkeypatch):
    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", lambda _params: 0)
    job = CronJobDef(id="notifications", enabled=True, schedule="*/15 * * * *")
    assert runner.build_scheduler().run(job) == 0
    rows = _runs("notifications")
    assert len(rows) == 1
    assert rows[0]["exit_code"] == 0
    assert rows[0]["finished_at"] is not None
    assert rows[0]["duration_s"] is not None


def test_run_single_job_records_exception(monkeypatch):
    def _boom(_params):
        raise RuntimeError("boom")

    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", _boom)
    job = CronJobDef(id="notifications", enabled=True, schedule="*/15 * * * *")
    assert runner.build_scheduler().run(job) == 1
    assert _runs("notifications")[0]["exit_code"] == 1


def test_record_start_then_finish_updates_open_row():
    started = datetime(2026, 8, 15, 0, 15, tzinfo=timezone.utc)
    finished = started + timedelta(seconds=3)
    record_job_start("lemma_prefill", started)
    record_job_finish("lemma_prefill", finished_at=finished, exit_code=0, duration_s=3.21)
    rows = _runs("lemma_prefill")
    assert len(rows) == 1
    assert rows[0]["exit_code"] == 0
    assert rows[0]["duration_s"] == 3.21


def test_run_single_job_records_summary(monkeypatch):
    from app.services.admin_cron_run_service.scheduled import set_run_summary

    def _ok(_params):
        set_run_summary("A1: nl-it (3)", "generated=3, failed=0")
        return 0

    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", _ok)
    job = CronJobDef(id="notifications", enabled=True, schedule="*/15 * * * *")
    assert runner.build_scheduler().run(job) == 0
    assert _runs("notifications")[0]["summary"] == "A1: nl-it (3)\ngenerated=3, failed=0"


def test_prune_older_than_deletes_stale_rows():
    old = datetime(2026, 8, 1, 0, 15, tzinfo=timezone.utc)
    recent = datetime(2026, 8, 15, 8, 0, tzinfo=timezone.utc)
    record_job_start("notifications", old)
    record_job_finish("notifications", finished_at=old + timedelta(seconds=1), exit_code=0, duration_s=1)
    record_job_start("notifications", recent)
    record_job_finish(
        "notifications", finished_at=recent + timedelta(seconds=1), exit_code=0, duration_s=1
    )
    deleted = prune_older_than(days=7, now=datetime(2026, 8, 15, 12, 0, tzinfo=timezone.utc))
    assert deleted == 1
    kept = _runs("notifications")
    assert len(kept) == 1
    started = kept[0]["started_at"]
    if started.tzinfo is None:
        started = started.replace(tzinfo=timezone.utc)
    assert started >= recent


def test_run_single_job_unknown_id_fails():
    job = CronJobDef(id="not_a_real_job", enabled=True, schedule="*/15 * * * *")
    with patch.dict(runner._JOB_HANDLERS, {}, clear=False):
        assert runner.build_scheduler().run(job) == 1
