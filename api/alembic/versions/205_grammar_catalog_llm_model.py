"""grammar_catalog.llm_model: the text model that wrote a catalog generation's lesson list
(grammar_catalog.model is the generation's label and stays put when the LLM changes). Null for
the catalogs made before it was recorded.

Revision ID: 205_grammar_catalog_llm_model
Revises: 204_no_phrase_entry_kind
"""

import sqlalchemy as sa

from alembic import op

revision = "205_grammar_catalog_llm_model"
down_revision = "204_no_phrase_entry_kind"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("grammar_catalog", sa.Column("llm_model", sa.String(length=128), nullable=True))


def downgrade() -> None:
    op.drop_column("grammar_catalog", "llm_model")
