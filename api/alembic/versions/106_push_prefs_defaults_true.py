"""Default push prefs true for new users

Revision ID: 106_push_prefs_defaults_true
Revises: 105_grammar_tag_is_primary
Create Date: 2026-04-07

"""

import sqlalchemy as sa

from alembic import op

revision = "106_push_prefs_defaults_true"
down_revision = "105_grammar_tag_is_primary"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Ensure DB-level defaults match our desired behavior for new users.
    op.alter_column(
        "user",
        "push_card_creation_enabled",
        existing_type=sa.Boolean(),
        nullable=False,
        server_default=sa.true(),
    )
    op.alter_column(
        "user",
        "push_cards_due_enabled",
        existing_type=sa.Boolean(),
        nullable=False,
        server_default=sa.true(),
    )
    op.alter_column(
        "user",
        "push_daily_reminder_enabled",
        existing_type=sa.Boolean(),
        nullable=False,
        server_default=sa.true(),
    )


def downgrade() -> None:
    op.alter_column(
        "user",
        "push_daily_reminder_enabled",
        existing_type=sa.Boolean(),
        nullable=False,
        server_default=sa.false(),
    )
    op.alter_column(
        "user",
        "push_cards_due_enabled",
        existing_type=sa.Boolean(),
        nullable=False,
        server_default=sa.false(),
    )
    op.alter_column(
        "user",
        "push_card_creation_enabled",
        existing_type=sa.Boolean(),
        nullable=False,
        server_default=sa.false(),
    )

