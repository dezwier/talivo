"""Add lemma indexes for concept/language lookups.

Revision ID: 153_lemma_concept_lang_idx
Revises: 152_drop_gb_usage_log
Create Date: 2026-08-14
"""

from alembic import op

revision = "153_lemma_concept_lang_idx"
down_revision = "152_drop_gb_usage_log"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_index(
        "ix_lemma_concept_id_language_code",
        "lemma",
        ["concept_id", "language_code"],
        unique=False,
    )
    op.create_index(
        "ix_lemma_language_code",
        "lemma",
        ["language_code"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index("ix_lemma_language_code", table_name="lemma")
    op.drop_index("ix_lemma_concept_id_language_code", table_name="lemma")
