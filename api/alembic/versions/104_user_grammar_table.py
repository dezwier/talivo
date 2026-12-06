"""Create user_grammar for grammar article read tracking and favorites.

Revision ID: 104_user_grammar_tbl
Revises: 103_cr_user_concept_idx
Create Date: 2026-04-03

"""
import sqlalchemy as sa

from alembic import op

revision = "104_user_grammar_tbl"
down_revision = "103_cr_user_concept_idx"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "user_grammar",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("grammar_article_id", sa.Integer(), nullable=False),
        sa.Column("is_favorite", sa.Boolean(), nullable=False, server_default="false"),
        sa.Column("total_read_seconds", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("session_started_at", sa.DateTime(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["grammar_article_id"], ["grammar_article.id"]),
        sa.ForeignKeyConstraint(["user_id"], ["user.id"]),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "user_id",
            "grammar_article_id",
            name="uq_user_grammar_user_article",
        ),
    )
    op.create_index(
        op.f("ix_user_grammar_user_id"),
        "user_grammar",
        ["user_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_user_grammar_grammar_article_id"),
        "user_grammar",
        ["grammar_article_id"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(op.f("ix_user_grammar_grammar_article_id"), table_name="user_grammar")
    op.drop_index(op.f("ix_user_grammar_user_id"), table_name="user_grammar")
    op.drop_table("user_grammar")
