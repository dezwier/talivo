"""Record generation instructions independently of model. Historical provenance is unknown."""

import sqlalchemy as sa

from alembic import op

revision = "226_prompt_versions"
down_revision = "225_breakdown_writer"
branch_labels = None
depends_on = None

_COLUMNS = (
    ("lemma_version", "prompt_version"),
    ("grammar_breakdown", "prompt_version"),
    ("theory_card", "catalog_prompt_version"),
    ("theory_card", "card_prompt_version"),
)


def upgrade() -> None:
    for table, field in _COLUMNS:
        op.add_column(table, sa.Column(field, sa.Text(), nullable=True))


def downgrade() -> None:
    for table, field in reversed(_COLUMNS):
        op.drop_column(table, field)
