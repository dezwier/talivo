"""Talivo's cron jobs on the shared lfd-jobs scheduler: YAML, due logic, staggering."""
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from unittest.mock import patch

from lfd_jobs import Scheduler

from app.crons import runner
from app.crons.config import load_cron_config

_CRON_JOB_ORDER = [
    "notifications",
    "trophies",
    "analytics_prune",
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
    assert job.params.get("topics") == ["A1 Vocab"]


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


UTC = timezone.utc


class _Log:
    """In-memory run log: remembers when each job last started."""

    def __init__(self, last: dict[str, datetime] | None = None):
        self.last = dict(last or {})

    def last_started(self, job_id):
        return self.last.get(job_id)

    def start(self, job_id, at):
        self.last[job_id] = at
        return job_id

    def finish(self, run, **_kw):
        pass


def _due_ids(now, last):
    s = Scheduler(lambda: load_cron_config().jobs, runner._JOB_HANDLERS, _Log(last))
    return [job.id for job in s.due(now)]


def _ran_everything_before(now):
    """Every job ran just before the previous tick: only this tick's fires are due."""
    return {job.id: now - timedelta(minutes=15) for job in load_cron_config().jobs}


def test_daily_jobs_are_staggered_by_hour():
    for when, expected in [
        (datetime(2026, 8, 13, 8, 15, tzinfo=UTC), ["notifications"]),
        (datetime(2026, 8, 13, 0, 16, tzinfo=UTC), ["notifications", "trophies"]),  # late start
        (datetime(2026, 8, 13, 1, 0, tzinfo=UTC), ["notifications", "lemma_prefill"]),
        (datetime(2026, 8, 13, 2, 0, tzinfo=UTC), ["notifications", "grammar_catalog"]),
        (datetime(2026, 8, 13, 3, 0, tzinfo=UTC), ["notifications", "grammar_articles"]),
        (datetime(2026, 8, 13, 4, 0, tzinfo=UTC), ["notifications", "grammar_article_quiz"]),
    ]:
        assert _due_ids(when, _ran_everything_before(when)) == expected, when


def test_a_job_runs_once_per_fire_even_with_a_late_or_second_tick():
    now = datetime(2026, 8, 13, 1, 14, 59, tzinfo=UTC)
    assert "lemma_prefill" not in _due_ids(now, {"lemma_prefill": datetime(2026, 8, 13, 1, 0, 30, tzinfo=UTC)})


def test_daily_platform_tick_still_runs_each_daily_job_once():
    # Railway cron at 00:05: yesterday's 00:15 to 04:00 runs were never started.
    now = datetime(2026, 8, 13, 0, 5, tzinfo=UTC)
    yesterday = {job.id: datetime(2026, 8, 12, 0, 5, tzinfo=UTC) for job in load_cron_config().jobs}
    assert _due_ids(now, yesterday) == [
        "notifications", "trophies", "lemma_prefill", "grammar_catalog", "grammar_articles", "grammar_article_quiz",
    ]


def test_scheduled_pass_runs_due_jobs_and_prunes(monkeypatch):
    ran = []
    monkeypatch.setattr(runner, "AdminRunLog", lambda: _Log(_ran_everything_before(datetime.now(UTC))))

    @contextmanager
    def free(*_a, **_k):
        yield True

    monkeypatch.setattr(runner, "advisory_lock", free)
    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", lambda p: ran.append("notifications") or 0)
    with patch.object(runner, "prune_older_than") as prune:
        assert runner.run_scheduled_pass() == 0
    assert "notifications" in ran and prune.called
