"""Add grammar_catalog.quiz JSON question bank.

Revision ID: 164_grammar_catalog_quiz
Revises: 163_merge_grammar_article
Create Date: 2026-08-23
"""
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB

from alembic import op

# pylint: disable=no-member

revision = "164_grammar_catalog_quiz"
down_revision = "163_merge_grammar_article"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    json_type = JSONB() if bind.dialect.name == "postgresql" else sa.JSON()
    op.add_column("grammar_catalog", sa.Column("quiz", json_type, nullable=True))


def downgrade() -> None:
    op.drop_column("grammar_catalog", "quiz")
