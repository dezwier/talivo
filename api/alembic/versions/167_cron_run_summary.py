"""Store a hover summary on scheduled cron runs.

Revision ID: 167_cron_run_summary
Revises: 166_grammar_model
Create Date: 2026-08-25
"""
import sqlalchemy as sa

from alembic import op

revision = "167_cron_run_summary"
down_revision = "166_grammar_model"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "scheduled_cron_run",
        sa.Column("summary", sa.Text(), nullable=True),
    )


def downgrade() -> None:
    op.drop_column("scheduled_cron_run", "summary")
