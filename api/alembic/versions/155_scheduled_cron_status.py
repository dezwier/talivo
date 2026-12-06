"""Last-run row per platform-scheduled cron job.

Revision ID: 155_scheduled_cron
Revises: 154_media_mtime
Create Date: 2026-08-15
"""

import sqlalchemy as sa

from alembic import op

revision = "155_scheduled_cron"
down_revision = "154_media_mtime"
branch_labels = None
depends_on = None


def upgrade() -> None:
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


def downgrade() -> None:
    op.drop_table("scheduled_cron_status")
