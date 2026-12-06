"""Add user_grammar.is_read; backfill from the former 30s dwell threshold.

Revision ID: 171_ug_is_read
Revises: 170_grammar_read_reconcile
Create Date: 2026-09-01
"""
import sqlalchemy as sa

from alembic import op

revision = "171_ug_is_read"
down_revision = "170_grammar_read_reconcile"
branch_labels = None
depends_on = None

# Former catalog "read" rule: total_read_seconds >= 30. Used only here so existing
# checkmarks survive; runtime read status is user_grammar.is_read.
_FORMER_READ_SECONDS = 30


def upgrade() -> None:
    op.add_column(
        "user_grammar",
        sa.Column(
            "is_read",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
    )
    op.execute(
        sa.text(
            "UPDATE user_grammar SET is_read = true "
            "WHERE total_read_seconds >= :threshold"
        ).bindparams(threshold=_FORMER_READ_SECONDS)
    )


def downgrade() -> None:
    op.drop_column("user_grammar", "is_read")
