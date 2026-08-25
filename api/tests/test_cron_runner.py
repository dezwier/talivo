"""Tests for the shared cron runner schedule matching."""
import logging
from datetime import datetime, timezone
from unittest.mock import patch

from app.crons.config import load_cron_config
from app.crons.runner import cron_matches_now, run_scheduled_pass

_CRON_JOB_ORDER = [
    "notifications",
    "trophies",
    "image_prefill",
    "lemma_prefill",
    "grammar_breakdown_prefill",
    "grammar_import",
    "grammar_catalog",
    "grammar_articles",
    "grammar_article_quiz",
    "grammar_tag_lemmas",
]


def test_cron_yaml_job_order():
    assert [j.id for j in load_cron_config().jobs] == _CRON_JOB_ORDER


def test_lemma_prefill_yaml_schedule_is_daily_not_every_fifteen_minutes():
    job = next(j for j in load_cron_config().jobs if j.id == "lemma_prefill")
    assert job.enabled
    assert job.schedule == "0 1 * * *"
    assert job.params.get("topics") == ["Vocab A1 - Nouns"]


def test_grammar_catalog_job_runs_nightly_with_max_one():
    job = next(j for j in load_cron_config().jobs if j.id == "grammar_catalog")
    assert job.enabled is True
    assert job.schedule == "0 2 * * *"
    assert job.params.get("count") == 100
    assert job.params.get("pairs") is None
    assert job.params.get("max_pairs") == 1


def test_grammar_articles_job_runs_nightly_after_catalog_with_max_twenty():
    job = next(j for j in load_cron_config().jobs if j.id == "grammar_articles")
    assert job.enabled is True
    assert job.schedule == "0 3 * * *"
    assert job.params.get("max_pairs") == 20


def test_grammar_article_quiz_job_runs_nightly_after_articles_with_max_twenty():
    job = next(j for j in load_cron_config().jobs if j.id == "grammar_article_quiz")
    assert job.enabled is True
    assert job.schedule == "0 4 * * *"
    assert job.params.get("max_pairs") == 20


def test_cron_env_enabled_toggle_is_ignored(monkeypatch):
    monkeypatch.setenv("CRON_NOTIFICATIONS_ENABLED", "false")
    job = next(j for j in load_cron_config().jobs if j.id == "notifications")
    assert job.enabled is True


def test_daily_schedule_matches_0015_tick_including_late_start():
    schedule = "15 0 * * *"
    utc = timezone.utc
    assert cron_matches_now(schedule, datetime(2026, 8, 13, 0, 15, tzinfo=utc))
    assert cron_matches_now(schedule, datetime(2026, 8, 13, 0, 16, 28, tzinfo=utc))
    assert cron_matches_now(schedule, datetime(2026, 8, 13, 0, 29, 59, tzinfo=utc))
    assert not cron_matches_now(schedule, datetime(2026, 8, 13, 0, 0, tzinfo=utc))
    assert not cron_matches_now(schedule, datetime(2026, 8, 13, 0, 30, tzinfo=utc))
    for hour in range(1, 24):
        assert not cron_matches_now(schedule, datetime(2026, 8, 13, hour, 15, tzinfo=utc))


def test_quarter_hour_schedule_matches_each_tick_including_late_start():
    schedule = "*/15 * * * *"
    utc = timezone.utc
    assert cron_matches_now(schedule, datetime(2026, 8, 13, 8, 0, tzinfo=utc))
    assert cron_matches_now(schedule, datetime(2026, 8, 13, 8, 1, 15, tzinfo=utc))
    assert cron_matches_now(schedule, datetime(2026, 8, 13, 8, 15, tzinfo=utc))
    assert cron_matches_now(schedule, datetime(2026, 8, 13, 8, 16, 28, tzinfo=utc))
    assert cron_matches_now(schedule, datetime(2026, 8, 13, 8, 30, tzinfo=utc))
    assert cron_matches_now(schedule, datetime(2026, 8, 13, 8, 45, tzinfo=utc))
    # 08:07 is still inside the 08:00 tick window.
    assert cron_matches_now(schedule, datetime(2026, 8, 13, 8, 7, tzinfo=utc))


def test_scheduled_pass_staggers_daily_gemini_jobs_by_hour():
    utc = timezone.utc
    with patch("app.crons.runner.run_single_job", return_value=0) as run_job:
        run_scheduled_pass(datetime(2026, 8, 13, 8, 15, tzinfo=utc))
    assert [call.args[0].id for call in run_job.call_args_list] == ["notifications"]

    with patch("app.crons.runner.run_single_job", return_value=0) as run_job:
        run_scheduled_pass(datetime(2026, 8, 13, 0, 15, tzinfo=utc))
    assert [call.args[0].id for call in run_job.call_args_list] == [
        "notifications",
        "trophies",
    ]

    with patch("app.crons.runner.run_single_job", return_value=0) as run_job:
        run_scheduled_pass(datetime(2026, 8, 13, 1, 0, tzinfo=utc))
    assert [call.args[0].id for call in run_job.call_args_list] == [
        "notifications",
        "lemma_prefill",
    ]

    with patch("app.crons.runner.run_single_job", return_value=0) as run_job:
        run_scheduled_pass(datetime(2026, 8, 13, 1, 14, 59, tzinfo=utc))
    assert [call.args[0].id for call in run_job.call_args_list] == [
        "notifications",
        "lemma_prefill",
    ]

    with patch("app.crons.runner.run_single_job", return_value=0) as run_job:
        run_scheduled_pass(datetime(2026, 8, 13, 1, 15, tzinfo=utc))
    assert [call.args[0].id for call in run_job.call_args_list] == ["notifications"]

    with patch("app.crons.runner.run_single_job", return_value=0) as run_job:
        run_scheduled_pass(datetime(2026, 8, 13, 2, 0, tzinfo=utc))
    assert [call.args[0].id for call in run_job.call_args_list] == [
        "notifications",
        "grammar_catalog",
    ]

    with patch("app.crons.runner.run_single_job", return_value=0) as run_job:
        run_scheduled_pass(datetime(2026, 8, 13, 3, 0, tzinfo=utc))
    assert [call.args[0].id for call in run_job.call_args_list] == [
        "notifications",
        "grammar_articles",
    ]

    with patch("app.crons.runner.run_single_job", return_value=0) as run_job:
        run_scheduled_pass(datetime(2026, 8, 13, 4, 0, tzinfo=utc))
    assert [call.args[0].id for call in run_job.call_args_list] == [
        "notifications",
        "grammar_article_quiz",
    ]


def test_scheduled_pass_logs_duration(caplog):
    utc = timezone.utc
    with patch("app.crons.runner.run_single_job", return_value=0):
        with caplog.at_level(logging.INFO, logger="app.crons.runner"):
            run_scheduled_pass(datetime(2026, 8, 13, 8, 15, tzinfo=utc))
    assert any("cron scheduled pass jobs_run=1" in rec.getMessage() for rec in caplog.records)
    assert any("duration_s=" in rec.getMessage() for rec in caplog.records)
