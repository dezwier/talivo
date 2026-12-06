"""Background jobs in Postgres instead of Redis/ARQ (shared lfd-jobs queue).

- lfd_jobs: the job queue (learnfromdata shared/jobs), status polled by the app.
- card_setup_state: a new card's setup progress (was Redis card_setup:<concept_id>).
- admin_cron_run, admin_cron_run_log: admin prefill runs and their logs (were Redis keys).

Revision ID: 179_lfd_job_queue
Revises: 178_content_report_targets
Create Date: 2026-12-06
"""

import sqlalchemy as sa
from lfd_jobs.queue import jobs_table
from sqlalchemy import MetaData

from alembic import op

revision = "179_lfd_job_queue"
down_revision = "178_content_report_targets"
branch_labels = None
depends_on = None


def upgrade() -> None:
    jobs_table(MetaData()).create(op.get_bind(), checkfirst=True)
    op.create_table(
        "card_setup_state",
        sa.Column("concept_id", sa.Integer(), primary_key=True),
        sa.Column("data", sa.JSON(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
    )
    op.create_index("ix_card_setup_state_updated_at", "card_setup_state", ["updated_at"])
    op.create_table(
        "admin_cron_run",
        sa.Column("id", sa.String(length=64), primary_key=True),
        sa.Column("job_type", sa.String(length=64), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False),
        sa.Column("started_at", sa.DateTime(), nullable=False),
        sa.Column("finished_at", sa.DateTime(), nullable=True),
        sa.Column("cancel_requested", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("data", sa.JSON(), nullable=False),
    )
    op.create_index("ix_admin_cron_run_started_at", "admin_cron_run", ["started_at"])
    op.create_index("ix_admin_cron_run_job_type_status", "admin_cron_run", ["job_type", "status"])
    op.create_table(
        "admin_cron_run_log",
        sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
        sa.Column("run_id", sa.String(length=64), nullable=False),
        sa.Column("line", sa.Text(), nullable=False),
    )
    op.create_index("ix_admin_cron_run_log_run_id", "admin_cron_run_log", ["run_id"])


def downgrade() -> None:
    op.drop_table("admin_cron_run_log")
    op.drop_table("admin_cron_run")
    op.drop_table("card_setup_state")
    jobs_table(MetaData()).drop(op.get_bind(), checkfirst=True)
