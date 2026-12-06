"""Add `step` ordering column to grammar_catalog.

`step` represents the feature order within the YAML file for a given language
(1..#features).
"""

import sqlalchemy as sa

from alembic import op

revision = "099_add_step_to_grammar_catalog"
down_revision = "098_catalog_lemma_to_tag"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("grammar_catalog", sa.Column("step", sa.Integer(), nullable=True))  # pylint: disable=no-member


def downgrade() -> None:
    op.drop_column("grammar_catalog", "step")  # pylint: disable=no-member

