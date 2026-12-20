"""theory_card.repetition: how much reviewing a card's bit needs, "once" or "drill".

The catalog prompt now judges it per card (catalog_prompt.REPETITIONS). Cards made before stay
NULL (not judged) until a migration fills them in or a new catalog replaces them.

Revision ID: 220_theory_card_repetition
Revises: 219_new_word_fixes
"""

import sqlalchemy as sa

from alembic import op

revision = "220_theory_card_repetition"
down_revision = "219_new_word_fixes"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("theory_card", sa.Column("repetition", sa.String(length=8), nullable=True))


def downgrade() -> None:
    op.drop_column("theory_card", "repetition")
