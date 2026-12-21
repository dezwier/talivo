"""Record the breakdown writer separately from its source lemma version."""

import sqlalchemy as sa

from alembic import op

revision = "225_breakdown_writer"
down_revision = "224_word_details"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("grammar_breakdown", sa.Column("generated_by", sa.String(64), nullable=True))


def downgrade() -> None:
    op.drop_column("grammar_breakdown", "generated_by")
