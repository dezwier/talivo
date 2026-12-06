"""Admin cron run metadata and log tables

Revision ID: 150_admin_cron_run
Revises: 149_oxford_to_vocab
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "150_admin_cron_run"
down_revision = "149_oxford_to_vocab"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "admin_cron_run",
        sa.Column("id", sa.String(length=36), nullable=False),
        sa.Column("job_type", sa.String(length=64), nullable=False),
        sa.Column("status", sa.String(length=32), nullable=False),
        sa.Column("max_items", sa.Integer(), nullable=False),
        sa.Column("matched_concept_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("admin_user_id", sa.Integer(), nullable=False),
        sa.Column("exit_code", sa.Integer(), nullable=True),
        sa.Column("stats_json", sa.Text(), nullable=True),
        sa.Column("filters_json", sa.Text(), nullable=True),
        sa.Column("cancel_requested", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("started_at", sa.DateTime(), nullable=False),
        sa.Column("finished_at", sa.DateTime(), nullable=True),
        sa.ForeignKeyConstraint(["admin_user_id"], ["user.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_admin_cron_run_job_type", "admin_cron_run", ["job_type"], unique=False)
    op.create_index("ix_admin_cron_run_status", "admin_cron_run", ["status"], unique=False)

    op.create_table(
        "admin_cron_run_log",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("run_id", sa.String(length=36), nullable=False),
        sa.Column("line", sa.Text(), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["run_id"], ["admin_cron_run.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_admin_cron_run_log_run_id", "admin_cron_run_log", ["run_id"], unique=False)


def downgrade() -> None:
    op.drop_index("ix_admin_cron_run_log_run_id", table_name="admin_cron_run_log")
    op.drop_table("admin_cron_run_log")
    op.drop_index("ix_admin_cron_run_status", table_name="admin_cron_run")
    op.drop_index("ix_admin_cron_run_job_type", table_name="admin_cron_run")
    op.drop_table("admin_cron_run")
