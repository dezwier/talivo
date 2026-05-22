"""Drop grammar_breakdown_usage_log (quota merged into concept_creation_log).

Revision ID: 152_drop_grammar_breakdown_usage_log
Revises: 151_app_setting
Create Date: 2026-05-22
"""

from alembic import op
import sqlalchemy as sa

revision = "152_drop_grammar_breakdown_usage_log"
down_revision = "151_app_setting"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(
        """
        DELETE FROM app_setting
        WHERE key IN (
            'grammar_breakdown_limit_free',
            'grammar_breakdown_limit_subscriber'
        )
        """
    )
    op.drop_index(
        op.f("ix_grammar_breakdown_usage_log_user_id"),
        table_name="grammar_breakdown_usage_log",
    )
    op.drop_table("grammar_breakdown_usage_log")


def downgrade() -> None:
    op.create_table(
        "grammar_breakdown_usage_log",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["user.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        op.f("ix_grammar_breakdown_usage_log_user_id"),
        "grammar_breakdown_usage_log",
        ["user_id"],
        unique=False,
    )
