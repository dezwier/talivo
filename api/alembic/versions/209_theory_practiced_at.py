"""user_theory_card.practiced_at: when a practice lesson last answered the card's questions.

The Course path's practice stop is done when its practice lesson is completed; the server
remembers it per card in the deck. Nullable, no backfill.

Revision ID: 209_theory_practiced_at
Revises: 208_theory_cards
"""

import sqlalchemy as sa

from alembic import op

revision = "209_theory_practiced_at"
down_revision = "208_theory_cards"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("user_theory_card", sa.Column("practiced_at", sa.DateTime(), nullable=True))


def downgrade() -> None:
    op.drop_column("user_theory_card", "practiced_at")
