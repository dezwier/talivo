"""History persistence for YAML-scheduled crons."""
from datetime import datetime, timedelta, timezone
from unittest.mock import patch

from app.crons.config import CronJobDef
from app.crons import runner
from app.services.admin_cron_run_service.scheduled import (
    list_runs_since,
    prune_older_than,
    record_job_finish,
    record_job_start,
    run_status,
)


def test_run_single_job_records_success(monkeypatch):
    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", lambda _params: 0)
    job = CronJobDef(id="notifications", enabled=True, schedule="*/15 * * * *")
    assert runner.run_single_job(job) == 0
    since = datetime.now(timezone.utc) - timedelta(hours=1)
    rows = list_runs_since(since=since)["notifications"]
    assert len(rows) == 1
    assert rows[0].exit_code == 0
    assert rows[0].finished_at is not None
    assert rows[0].duration_s is not None


def test_run_single_job_records_exception(monkeypatch):
    def _boom(_params):
        raise RuntimeError("boom")

    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", _boom)
    job = CronJobDef(id="notifications", enabled=True, schedule="*/15 * * * *")
    assert runner.run_single_job(job) == 1
    since = datetime.now(timezone.utc) - timedelta(hours=1)
    row = list_runs_since(since=since)["notifications"][0]
    assert row.exit_code == 1


def test_record_start_then_finish_updates_open_row():
    started = datetime(2026, 8, 15, 0, 15, tzinfo=timezone.utc)
    finished = started + timedelta(seconds=3)
    record_job_start("lemma_prefill", started)
    record_job_finish("lemma_prefill", finished_at=finished, exit_code=0, duration_s=3.21)
    rows = list_runs_since(since=started - timedelta(minutes=1), job_id="lemma_prefill")[
        "lemma_prefill"
    ]
    assert len(rows) == 1
    assert rows[0].exit_code == 0
    assert rows[0].duration_s == 3.21
    assert run_status(rows[0], now=finished + timedelta(minutes=1)) == "ok"


def test_run_single_job_records_summary(monkeypatch):
    from app.services.admin_cron_run_service.scheduled import set_run_summary

    def _ok(_params):
        set_run_summary("A1: nl-it (3)", "generated=3, failed=0")
        return 0

    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", _ok)
    job = CronJobDef(id="notifications", enabled=True, schedule="*/15 * * * *")
    assert runner.run_single_job(job) == 0
    since = datetime.now(timezone.utc) - timedelta(hours=1)
    row = list_runs_since(since=since)["notifications"][0]
    assert row.summary == "A1: nl-it (3)\ngenerated=3, failed=0"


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
    kept = list_runs_since(since=datetime(2026, 8, 8, tzinfo=timezone.utc))["notifications"]
    assert len(kept) == 1
    started = kept[0].started_at
    if started.tzinfo is None:
        started = started.replace(tzinfo=timezone.utc)
    assert started >= recent


def test_run_single_job_unknown_id_records_failure():
    job = CronJobDef(id="not_a_real_job", enabled=True, schedule="*/15 * * * *")
    with patch.dict(runner._JOB_HANDLERS, {}, clear=False):
        assert runner.run_single_job(job) == 1
    since = datetime.now(timezone.utc) - timedelta(hours=1)
    row = list_runs_since(since=since)["not_a_real_job"][0]
    assert row.exit_code == 1


def test_run_status_partial_when_summary_reports_item_failures():
    """A job that completed but skipped items is partial, not failed."""
    from app.services.admin_cron_run_service.scheduled import build_cron_history_snapshot

    started = datetime(2026, 9, 1, 2, 1, tzinfo=timezone.utc)
    record_job_start("grammar_catalog", started)
    record_job_finish(
        "grammar_catalog",
        finished_at=started + timedelta(seconds=146),
        exit_code=0,
        duration_s=146,
        summary="Pairs: en-tl\ngenerated=0, skipped=0, failed=1",
    )
    row = list_runs_since(since=started - timedelta(minutes=1), job_id="grammar_catalog")[
        "grammar_catalog"
    ][0]
    assert run_status(row, now=started + timedelta(minutes=5)) == "partial"
    snapshot = build_cron_history_snapshot(now=started + timedelta(minutes=5))
    job = next(item for item in snapshot["jobs"] if item["id"] == "grammar_catalog")
    assert job["status"] == "partial"
    assert job["ok_n"] == 0
    assert job["partial_n"] == 1
    assert job["fail_n"] == 0


def test_run_status_failed_when_process_exits_non_zero():
    from app.services.admin_cron_run_service.scheduled import build_cron_history_snapshot

    started = datetime(2026, 9, 1, 4, 1, tzinfo=timezone.utc)
    record_job_start("grammar_article_quiz", started)
    record_job_finish(
        "grammar_article_quiz",
        finished_at=started + timedelta(seconds=12),
        exit_code=1,
        duration_s=12,
        summary="generated=0, failed=0",
    )
    row = list_runs_since(
        since=started - timedelta(minutes=1), job_id="grammar_article_quiz"
    )["grammar_article_quiz"][0]
    assert run_status(row, now=started + timedelta(minutes=5)) == "failed"
    snapshot = build_cron_history_snapshot(now=started + timedelta(minutes=5))
    job = next(item for item in snapshot["jobs"] if item["id"] == "grammar_article_quiz")
    assert job["status"] == "failed"
    assert job["partial_n"] == 0
    assert job["fail_n"] == 1


def test_run_status_running_and_never():
    started = datetime(2026, 8, 15, 8, 19, tzinfo=timezone.utc)
    run_id = record_job_start("notifications", started)
    assert run_id
    rows = list_runs_since(since=started - timedelta(minutes=1))["notifications"]
    assert run_status(rows[0], now=datetime(2026, 8, 15, 8, 20, tzinfo=timezone.utc)) == "running"
    assert run_status(None) == "never"
