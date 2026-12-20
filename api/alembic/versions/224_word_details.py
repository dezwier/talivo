"""Language-specific forms and classifications for word cards."""

import sqlalchemy as sa

from alembic import op

revision = "224_word_details"
down_revision = "223_lt_repetition_b1_c2"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("lemma_word", sa.Column("details", sa.JSON(), nullable=True))


def downgrade() -> None:
    op.drop_column("lemma_word", "details")
