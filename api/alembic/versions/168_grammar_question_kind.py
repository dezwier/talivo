"""Add grammar_question.kind (theory vs practice).

Revision ID: 168_grammar_question_kind
Revises: 167_cron_run_summary
Create Date: 2026-08-25
"""
import sqlalchemy as sa

from alembic import op

revision = "168_grammar_question_kind"
down_revision = "167_cron_run_summary"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "grammar_question",
        sa.Column("kind", sa.String(length=16), nullable=True),
    )


def downgrade() -> None:
    op.drop_column("grammar_question", "kind")
