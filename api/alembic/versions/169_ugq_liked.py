"""Add liked/disliked on user_grammar_question.

Revision ID: 169_ugq_liked
Revises: 168_grammar_question_kind
Create Date: 2026-08-25
"""
from alembic import op
import sqlalchemy as sa

revision = "169_ugq_liked"
down_revision = "168_grammar_question_kind"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "user_grammar_question",
        sa.Column(
            "liked",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
    )
    op.add_column(
        "user_grammar_question",
        sa.Column(
            "disliked",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
    )


def downgrade() -> None:
    op.drop_column("user_grammar_question", "disliked")
    op.drop_column("user_grammar_question", "liked")
