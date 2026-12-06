"""Add word_type column to topic.

Revision ID: 131_topic_word_type
Revises: 130_concept_lexicon
Create Date: 2026-05-19

"""
import sqlalchemy as sa

from alembic import op

revision = "131_topic_word_type"
down_revision = "130_concept_lexicon"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "topic",
        sa.Column("word_type", sa.String(length=16), nullable=True),
    )
    op.execute("UPDATE topic SET word_type = 'words' WHERE name LIKE 'Oxford%'")
    op.execute("UPDATE topic SET word_type = 'sentences' WHERE word_type IS NULL")
    op.alter_column(
        "topic",
        "word_type",
        existing_type=sa.String(length=16),
        nullable=False,
        server_default="sentences",
    )


def downgrade() -> None:
    op.drop_column("topic", "word_type")
