"""Add last_daily_reminder_sent_at to user

Revision ID: 107_last_daily_reminder_sent_at
Revises: 106_push_prefs_defaults_true
Create Date: 2026-04-07

"""

import sqlalchemy as sa

from alembic import op

revision = "107_last_daily_reminder_sent_at"
down_revision = "106_push_prefs_defaults_true"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("user", sa.Column("last_daily_reminder_sent_at", sa.DateTime(), nullable=True))


def downgrade() -> None:
    op.drop_column("user", "last_daily_reminder_sent_at")

