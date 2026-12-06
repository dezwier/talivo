"""Add lexicon metadata columns to concept.

Revision ID: 130_concept_lexicon
Revises: 129_ai_caption_usage_log
Create Date: 2026-05-18

"""
import sqlalchemy as sa

from alembic import op

revision = "130_concept_lexicon"
down_revision = "129_ai_caption_usage_log"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("concept", sa.Column("cefr", sa.String(length=4), nullable=True))
    op.add_column("concept", sa.Column("example_sentence", sa.Text(), nullable=True))
    op.add_column("concept", sa.Column("word_type", sa.String(length=32), nullable=True))


def downgrade() -> None:
    op.drop_column("concept", "word_type")
    op.drop_column("concept", "example_sentence")
    op.drop_column("concept", "cefr")
