"""Replace last-run status table with append-only scheduled cron history.

Revision ID: 156_scheduled_cron_run
Revises: 155_scheduled_cron
Create Date: 2026-08-15
"""

import sqlalchemy as sa

from alembic import op

revision = "156_scheduled_cron_run"
down_revision = "155_scheduled_cron"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_table("scheduled_cron_status")
    op.create_table(
        "scheduled_cron_run",
        sa.Column("id", sa.String(length=36), nullable=False),
        sa.Column("job_id", sa.String(length=64), nullable=False),
        sa.Column("started_at", sa.DateTime(), nullable=False),
        sa.Column("finished_at", sa.DateTime(), nullable=True),
        sa.Column("exit_code", sa.Integer(), nullable=True),
        sa.Column("duration_s", sa.Float(), nullable=True),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_scheduled_cron_run_job_id",
        "scheduled_cron_run",
        ["job_id"],
        unique=False,
    )
    op.create_index(
        "ix_scheduled_cron_run_job_started",
        "scheduled_cron_run",
        ["job_id", "started_at"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index("ix_scheduled_cron_run_job_started", table_name="scheduled_cron_run")
    op.drop_index("ix_scheduled_cron_run_job_id", table_name="scheduled_cron_run")
    op.drop_table("scheduled_cron_run")
    op.create_table(
        "scheduled_cron_status",
        sa.Column("job_id", sa.String(length=64), nullable=False),
        sa.Column("last_started_at", sa.DateTime(), nullable=False),
        sa.Column("last_finished_at", sa.DateTime(), nullable=True),
        sa.Column("last_ok_at", sa.DateTime(), nullable=True),
        sa.Column("last_exit_code", sa.Integer(), nullable=True),
        sa.Column("last_duration_s", sa.Float(), nullable=True),
        sa.PrimaryKeyConstraint("job_id"),
    )
