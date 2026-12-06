"""Set push_trophy_enabled default true

Revision ID: 108_push_trophy_default_true
Revises: 107_last_daily_reminder_sent_at
Create Date: 2026-04-07

"""

import sqlalchemy as sa

from alembic import op

revision = "108_push_trophy_default_true"
down_revision = "107_last_daily_reminder_sent_at"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.alter_column(
        "user",
        "push_trophy_enabled",
        existing_type=sa.Boolean(),
        nullable=False,
        server_default=sa.true(),
    )


def downgrade() -> None:
    op.alter_column(
        "user",
        "push_trophy_enabled",
        existing_type=sa.Boolean(),
        nullable=False,
        server_default=sa.false(),
    )

