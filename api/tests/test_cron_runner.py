"""Talivo's cron jobs on the shared lfd-jobs scheduler: YAML, due logic, staggering."""
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone

from lfd_jobs import Scheduler

from app.crons import runner
from app.crons.config import load_cron_config

_CRON_JOB_ORDER = [
    "notifications",
    "trophies",
    "vocab_image",
    "vocab_lemma",
    "vocab_breakdown",
    "theory_catalog",
    "theory_card",
]


def test_staging_disables_defaults_and_copied_settings(monkeypatch):
    from app.crons.config import cron_settings

    monkeypatch.setattr(cron_settings, "overlay", lambda: {
        "theory_card": {"enabled": True, "params": {"max_cards": 12}},
    })
    monkeypatch.setenv("RAILWAY_ENVIRONMENT_NAME", "staging")
    staging = load_cron_config().jobs
    assert staging and not any(job.enabled for job in staging)
    assert next(j for j in staging if j.id == "theory_card").params["max_cards"] == 12

    monkeypatch.setenv("RAILWAY_ENVIRONMENT_NAME", "production")
    enabled = {job.id for job in load_cron_config().jobs if job.enabled}
    assert {"notifications", "trophies", "vocab_lemma", "vocab_breakdown", "theory_card"} <= enabled


def test_cron_yaml_job_order():
    assert [j.id for j in load_cron_config().jobs] == _CRON_JOB_ORDER


def test_lemma_prefill_yaml_schedule_is_daily_not_every_fifteen_minutes():
    job = next(j for j in load_cron_config().jobs if j.id == "vocab_lemma")
    assert job.enabled
    assert job.schedule == "0 1 * * *"
    assert job.params.get("topics") is None  # all; public topics and A1.1 come first (admin_cards.priority)


def test_course_catalog_job_is_off_until_the_course_is_settled():
    job = next(j for j in load_cron_config().jobs if j.id == "theory_catalog")
    assert job.enabled is False
    assert job.schedule == "0 3 * * *"
    assert job.params.get("older") is False
    assert job.params.get("pairs") is None
    assert job.params.get("max_pairs") == 1


def test_theory_cards_job_is_off_until_the_course_is_settled():
    job = next(j for j in load_cron_config().jobs if j.id == "theory_card")
    assert job.enabled is False
    assert job.schedule == "0 4 * * *"
    assert job.params == {"pairs": None, "native": None, "learning": None, "max_cards": 100, "generation_model": None}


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
        (datetime(2026, 8, 13, 1, 0, tzinfo=UTC), ["notifications", "vocab_lemma"]),
        (datetime(2026, 8, 13, 2, 0, tzinfo=UTC), ["notifications", "vocab_breakdown"]),
        (datetime(2026, 8, 13, 3, 0, tzinfo=UTC), ["notifications"]),  # theory_catalog is off
        (datetime(2026, 8, 13, 4, 0, tzinfo=UTC), ["notifications"]),  # theory_card is off
        (datetime(2026, 8, 13, 6, 0, tzinfo=UTC), ["notifications"]),
    ]:
        assert _due_ids(when, _ran_everything_before(when)) == expected, when


def test_a_job_runs_once_per_fire_even_with_a_late_or_second_tick():
    now = datetime(2026, 8, 13, 1, 14, 59, tzinfo=UTC)
    assert "vocab_lemma" not in _due_ids(now, {"vocab_lemma": datetime(2026, 8, 13, 1, 0, 30, tzinfo=UTC)})


def test_daily_platform_tick_still_runs_each_daily_job_once():
    # Railway cron at 00:05: yesterday's 00:15 to 02:00 runs were never started.
    now = datetime(2026, 8, 13, 0, 5, tzinfo=UTC)
    yesterday = {job.id: datetime(2026, 8, 12, 0, 5, tzinfo=UTC) for job in load_cron_config().jobs}
    assert _due_ids(now, yesterday) == [
        "notifications", "trophies", "vocab_lemma", "vocab_breakdown",
    ]


def test_scheduled_pass_runs_due_jobs(monkeypatch):
    ran = []
    monkeypatch.setattr(runner, "SqlRunLog", lambda _engine: _Log(_ran_everything_before(datetime.now(UTC))))

    @contextmanager
    def free(*_a, **_k):
        yield True

    monkeypatch.setattr(runner, "advisory_lock", free)
    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", lambda p: ran.append("notifications") or 0)
    assert runner.main([]) == 0
    assert "notifications" in ran


def test_settings_left_for_removed_jobs_are_ignored():
    """lfd_cron_settings rows of removed jobs (the old Course's, theory_images; switched on, even) stay in the table: the
    scheduler neither lists nor runs them, and --job of one fails without running anything."""
    from app.crons.config import cron_settings

    for job_id in ("grammar_catalog", "grammar_articles", "grammar_article_quiz", "grammar_import",
                   "grammar_tag_lemmas", "theory_images"):
        cron_settings.put(job_id, {"enabled": True, "schedule": "0 5 * * *", "params": {}})
    assert [j.id for j in load_cron_config().jobs] == _CRON_JOB_ORDER
    now = datetime(2026, 8, 13, 5, 0, tzinfo=UTC)
    assert _due_ids(now, _ran_everything_before(now)) == ["notifications"]
    assert runner.main(["--job", "grammar_articles"]) == 1


def test_scheduled_runs_are_recorded_with_their_summary(monkeypatch):
    """The history the admin's Ops page shows (lfd_job_runs), with the job's note."""
    from lfd_jobs.runlog import SqlRunLog

    from app.core.database import engine
    from app.crons.summary import set_run_summary

    def _ok(_params):
        set_run_summary("A1: nl-it (3)", "generated=3, failed=0")
        return 0

    def _boom(_params):
        raise RuntimeError("boom")

    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", _ok)
    monkeypatch.setitem(runner._JOB_HANDLERS, "trophies", _boom)
    assert runner.main(["--job", "notifications"]) == 0
    assert runner.main(["--job", "trophies"]) == 1
    assert runner.main(["--job", "not_a_real_job"]) == 1
    ok, failed = SqlRunLog(engine).recent("notifications")[0], SqlRunLog(engine).recent("trophies")[0]
    assert ok["exit_code"] == 0 and ok["duration_s"] is not None and ok["finished_at"] is not None
    assert ok["summary"] == "A1: nl-it (3)\ngenerated=3, failed=0"
    assert failed["exit_code"] == 1


def test_notifications_run_while_a_long_job_holds_the_main_lock(monkeypatch):
    """A nightly LLM job holding "talivo-cron" must not skip the 15-minute notifications."""
    ran = []
    monkeypatch.setattr(runner, "SqlRunLog", lambda _engine: _Log(_ran_everything_before(datetime.now(UTC))))

    @contextmanager
    def lock(_engine, name):
        yield name != "talivo-cron"

    monkeypatch.setattr(runner, "advisory_lock", lock)
    monkeypatch.setitem(runner._JOB_HANDLERS, "notifications", lambda p: ran.append("notifications") or 0)
    monkeypatch.setitem(runner._JOB_HANDLERS, "trophies", lambda p: ran.append("trophies") or 0)
    assert runner.main([]) == 0
    assert ran == ["notifications"]


def test_every_cron_job_module_imports_on_its_own():
    """As `python -m app.crons.jobs.<job>` runs it: a fresh interpreter, nothing imported before."""
    import subprocess
    import sys

    for module in ("app.crons.jobs.vocab_breakdown", "app.crons.jobs.vocab_lemma", "app.crons.runner"):
        result = subprocess.run([sys.executable, "-c", f"import {module}"], capture_output=True, text=True)
        assert result.returncode == 0, f"{module}: {result.stderr[-500:]}"


def test_run_breakdown_is_a_table_per_topic_and_language():
    from app.crons.summary import RunBreakdown, set_run_summary, take_run_summary

    b = RunBreakdown("gpt-x")
    b.add(1, "nl", True, 3)
    b.add(1, "nl", False)
    b.add(2, "fr", True)
    b.add(3, "nl", True)  # no topic known
    table = b.table({1: "A1.2 Vocab", 2: "A1.1 Vocab"})
    assert table.split("\n") == [
        "Topic\tLanguage\tMade\tFailed\tModel",
        "A1.1 Vocab\tfr\t1\t0\tgpt-x",
        "A1.2 Vocab\tnl\t3\t1\tgpt-x",
        "no topic\tnl\t1\t0\tgpt-x",
    ]
    assert RunBreakdown("gpt-x").table() is None
    set_run_summary("made 5", table)
    assert take_run_summary().split("\n")[1] == "Topic\tLanguage\tMade\tFailed\tModel"


def test_run_breakdown_folds_the_rows_past_its_limit():
    from app.crons.summary import SUMMARY_MAX_CHARS, TABLE_MAX_ROWS, RunBreakdown

    b = RunBreakdown("gpt-6.1-terra-preview")
    for i in range(TABLE_MAX_ROWS + 5):
        b.add(f"A1.{i} Vocab", "en → nl", True, 2)
    lines = b.table().split("\n")
    assert len(lines) == TABLE_MAX_ROWS + 2
    assert lines[-1] == "+5 more\t—\t10\t0\tgpt-6.1-terra-preview"
    assert len(b.table()) < SUMMARY_MAX_CHARS - 100
