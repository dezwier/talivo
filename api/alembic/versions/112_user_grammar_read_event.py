"""Create user_grammar_read_event for daily article reading stats.

Revision ID: 112_user_grammar_read_event
Revises: 111_push_friend_req_pref
Create Date: 2026-04-10
"""

import sqlalchemy as sa

from alembic import op

revision = "112_user_grammar_read_event"
down_revision = "111_push_friend_req_pref"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "user_grammar_read_event",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("grammar_article_id", sa.Integer(), nullable=False),
        sa.Column("learning_language", sa.String(length=2), nullable=False),
        sa.Column("started_at", sa.DateTime(), nullable=False),
        sa.Column("ended_at", sa.DateTime(), nullable=False),
        sa.Column("duration_seconds", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["grammar_article_id"], ["grammar_article.id"]),
        sa.ForeignKeyConstraint(["learning_language"], ["languages.code"]),
        sa.ForeignKeyConstraint(["user_id"], ["user.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        op.f("ix_user_grammar_read_event_user_id"),
        "user_grammar_read_event",
        ["user_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_user_grammar_read_event_grammar_article_id"),
        "user_grammar_read_event",
        ["grammar_article_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_user_grammar_read_event_learning_language"),
        "user_grammar_read_event",
        ["learning_language"],
        unique=False,
    )
    op.create_index(
        op.f("ix_user_grammar_read_event_ended_at"),
        "user_grammar_read_event",
        ["ended_at"],
        unique=False,
    )
    op.create_index(
        "ix_ugre_user_ended_at",
        "user_grammar_read_event",
        ["user_id", "ended_at"],
        unique=False,
    )
    op.create_index(
        "ix_ugre_user_lang_ended_at",
        "user_grammar_read_event",
        ["user_id", "learning_language", "ended_at"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index("ix_ugre_user_lang_ended_at", table_name="user_grammar_read_event")
    op.drop_index("ix_ugre_user_ended_at", table_name="user_grammar_read_event")
    op.drop_index(op.f("ix_user_grammar_read_event_ended_at"), table_name="user_grammar_read_event")
    op.drop_index(
        op.f("ix_user_grammar_read_event_learning_language"),
        table_name="user_grammar_read_event",
    )
    op.drop_index(
        op.f("ix_user_grammar_read_event_grammar_article_id"),
        table_name="user_grammar_read_event",
    )
    op.drop_index(op.f("ix_user_grammar_read_event_user_id"), table_name="user_grammar_read_event")
    op.drop_table("user_grammar_read_event")
