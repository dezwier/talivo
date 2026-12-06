"""lfd_jobs as in lfd-jobs 0.3: subject, owner, progress, error_code, cancel, lease token.

Status "processing" becomes "running" (the app's status JSON still says "processing").

Revision ID: 180_lfd_jobs_v03
Revises: 179_lfd_job_queue
Create Date: 2026-12-06
"""

import sqlalchemy as sa

from alembic import op

revision = "180_lfd_jobs_v03"
down_revision = "179_lfd_job_queue"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("lfd_jobs", sa.Column("subject", sa.String(200), nullable=True))
    op.add_column("lfd_jobs", sa.Column("owner", sa.String(100), nullable=True))
    op.add_column("lfd_jobs", sa.Column("progress", sa.JSON(), nullable=True))
    op.add_column("lfd_jobs", sa.Column("error_code", sa.String(64), nullable=True))
    op.add_column("lfd_jobs", sa.Column("cancel_requested", sa.Boolean(), nullable=False, server_default=sa.false()))
    op.add_column("lfd_jobs", sa.Column("updated_at", sa.DateTime(timezone=True), nullable=True))
    op.add_column("lfd_jobs", sa.Column("lease_token", sa.String(36), nullable=True))
    op.execute("UPDATE lfd_jobs SET updated_at = COALESCE(finished_at, started_at, created_at)")
    op.execute("UPDATE lfd_jobs SET status = 'running' WHERE status = 'processing'")
    op.alter_column("lfd_jobs", "updated_at", nullable=False)
    op.create_index("ix_lfd_jobs_subject", "lfd_jobs", ["subject", "created_at"])
    op.create_index("ix_lfd_jobs_owner", "lfd_jobs", ["owner", "created_at"])


def downgrade() -> None:
    op.drop_index("ix_lfd_jobs_owner", table_name="lfd_jobs")
    op.drop_index("ix_lfd_jobs_subject", table_name="lfd_jobs")
    op.execute("UPDATE lfd_jobs SET status = 'processing' WHERE status = 'running'")
    op.execute("UPDATE lfd_jobs SET status = 'failed' WHERE status = 'cancelled'")
    for col in ("lease_token", "updated_at", "cancel_requested", "error_code", "progress", "owner", "subject"):
        op.drop_column("lfd_jobs", col)
