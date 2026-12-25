"""Trophies per subject: symbols and rules have their own rankings beside words, so a trophy says
which of the three it was won in. Every trophy so far was for words.

Revision ID: 233_trophy_subject
Revises: 232_symbol_card_shared_key
"""

import sqlalchemy as sa

from alembic import op

revision = "233_trophy_subject"
down_revision = "232_symbol_card_shared_key"
branch_labels = None
depends_on = None

_OLD = "uq_trophy_user_category_period_lang"
_NEW = "uq_trophy_user_subject_category_period_lang"


def upgrade() -> None:
    op.add_column("trophy", sa.Column("subject", sa.String(), nullable=False, server_default="words"))
    op.create_index("ix_trophy_subject", "trophy", ["subject"])
    op.drop_constraint(_OLD, "trophy", type_="unique")
    op.create_unique_constraint(
        _NEW, "trophy", ["user_id", "subject", "category", "period_type", "period_start", "language_code"]
    )


def downgrade() -> None:
    op.execute("DELETE FROM user_notification WHERE trophy_id IN (SELECT id FROM trophy WHERE subject <> 'words')")
    op.execute("DELETE FROM trophy WHERE subject <> 'words'")
    op.drop_constraint(_NEW, "trophy", type_="unique")
    op.create_unique_constraint(_OLD, "trophy", ["user_id", "category", "period_type", "period_start", "language_code"])
    op.drop_index("ix_trophy_subject", table_name="trophy")
    op.drop_column("trophy", "subject")
