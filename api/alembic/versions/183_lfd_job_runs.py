"""Scheduled and admin runs on the shared lfd-jobs tables.

- Scheduled-job history: scheduled_cron_run's rows move to lfd_job_runs (so the scheduler still
  knows when each job last ran).
- Scheduled-job settings: the platform config `cron_jobs` (one map of every job) becomes one
  lfd_cron_settings row per job that differs from crons.yaml.
- Admin prefill runs: the run is its admin_prefill job (lfd_jobs), its log in lfd_job_logs.
  admin_cron_run and admin_cron_run_log are dropped, with the jobs of those runs.

Revision ID: 183_lfd_job_runs
Revises: 182_lfd_events
"""

import json
from datetime import datetime, timezone
from pathlib import Path

import sqlalchemy as sa
from lfd_jobs import load_jobs
from lfd_jobs.logs import job_logs_table
from lfd_jobs.runlog import runs_table
from lfd_jobs.settings import cron_settings_table

from alembic import op

revision = "183_lfd_job_runs"
down_revision = "182_lfd_events"
branch_labels = None
depends_on = None

CRONS_YAML = Path(__file__).resolve().parents[2] / "app" / "crons" / "crons.yaml"


def upgrade() -> None:
    bind = op.get_bind()
    meta = sa.MetaData()
    runs_table(meta), job_logs_table(meta)
    settings = cron_settings_table(meta)
    meta.create_all(bind, checkfirst=True)
    tables = set(sa.inspect(bind).get_table_names())

    if "scheduled_cron_run" in tables:
        bind.execute(sa.text(
            "INSERT INTO lfd_job_runs (id, job_id, started_at, finished_at, exit_code, duration_s, summary) "
            "SELECT id, job_id, started_at AT TIME ZONE 'UTC', finished_at AT TIME ZONE 'UTC', exit_code, "
            "duration_s, summary FROM scheduled_cron_run"
        ))
        op.drop_table("scheduled_cron_run")

    raw = bind.execute(sa.text("SELECT value FROM lfd_config WHERE key = 'cron_jobs'")).scalar()
    stored = json.loads(raw) if raw else None
    if isinstance(stored, dict):
        defaults = {j.id: {"enabled": j.enabled, "schedule": j.schedule, "params": dict(j.params or {})}
                    for j in load_jobs(CRONS_YAML)}
        now = datetime.now(timezone.utc)
        for job_id, entry in stored.items():
            if job_id not in defaults or not isinstance(entry, dict):
                continue
            row = {**defaults[job_id], **{k: entry[k] for k in ("enabled", "schedule", "params") if k in entry}}
            if row != defaults[job_id]:
                bind.execute(settings.insert().values(job_id=job_id, updated_at=now, **row))
    bind.execute(sa.text("DELETE FROM lfd_config_history WHERE key = 'cron_jobs'"))
    bind.execute(sa.text("DELETE FROM lfd_config WHERE key = 'cron_jobs'"))

    bind.execute(sa.text("DELETE FROM lfd_jobs WHERE kind = 'admin_prefill'"))
    for table in ("admin_cron_run_log", "admin_cron_run"):
        if table in tables:
            op.drop_table(table)


def downgrade() -> None:
    op.create_table(
        "scheduled_cron_run",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("job_id", sa.String(64), nullable=False, index=True),
        sa.Column("started_at", sa.DateTime(), nullable=False),
        sa.Column("finished_at", sa.DateTime()),
        sa.Column("exit_code", sa.Integer()),
        sa.Column("duration_s", sa.Float()),
        sa.Column("summary", sa.Text()),
    )
    op.create_index("ix_scheduled_cron_run_job_started", "scheduled_cron_run", ["job_id", "started_at"])
    op.execute(
        "INSERT INTO scheduled_cron_run SELECT id, job_id, started_at AT TIME ZONE 'UTC', "
        "finished_at AT TIME ZONE 'UTC', exit_code, duration_s, summary FROM lfd_job_runs"
    )
    op.create_table(
        "admin_cron_run",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("job_type", sa.String(64), nullable=False),
        sa.Column("status", sa.String(20), nullable=False),
        sa.Column("started_at", sa.DateTime(), nullable=False, index=True),
        sa.Column("finished_at", sa.DateTime()),
        sa.Column("cancel_requested", sa.Boolean(), nullable=False),
        sa.Column("data", sa.JSON(), nullable=False),
    )
    op.create_index("ix_admin_cron_run_job_type_status", "admin_cron_run", ["job_type", "status"])
    op.create_table(
        "admin_cron_run_log",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("run_id", sa.String(64), nullable=False, index=True),
        sa.Column("line", sa.Text(), nullable=False),
    )
    op.execute("DELETE FROM lfd_jobs WHERE kind = 'admin_prefill'")
    # The admin's job settings go back to crons.yaml (the platform config `cron_jobs` is not restored).
    for table in ("lfd_job_logs", "lfd_cron_settings", "lfd_job_runs"):
        op.drop_table(table)
