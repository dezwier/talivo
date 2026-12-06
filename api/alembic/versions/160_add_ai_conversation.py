"""Create ai_conversation and ai_message tables

Revision ID: 160_ai_conversation
Revises: 159_ancient_languages
Create Date: 2026-08-18
"""

import sqlalchemy as sa

from alembic import op

revision = "160_ai_conversation"
down_revision = "159_ancient_languages"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "ai_conversation",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("language_code", sa.String(length=2), nullable=False),
        sa.Column("cefr_level", sa.String(length=2), nullable=False, server_default="B1"),
        sa.Column("title", sa.String(length=120), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["language_code"], ["languages.code"]),
        sa.ForeignKeyConstraint(["user_id"], ["user.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_ai_conversation_user_id",
        "ai_conversation",
        ["user_id"],
        unique=False,
    )
    op.create_index(
        "ix_ai_conversation_user_lang_updated",
        "ai_conversation",
        ["user_id", "language_code", "updated_at"],
        unique=False,
    )

    op.create_table(
        "ai_message",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("conversation_id", sa.Integer(), nullable=False),
        sa.Column("role", sa.String(length=16), nullable=False),
        sa.Column("text", sa.Text(), nullable=False),
        sa.Column("modality", sa.String(length=16), nullable=False),
        sa.Column("seq", sa.Integer(), nullable=False),
        sa.Column("audio_mtime", sa.Integer(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(
            ["conversation_id"],
            ["ai_conversation.id"],
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "conversation_id",
            "seq",
            name="uq_ai_message_conversation_seq",
        ),
    )
    op.create_index(
        "ix_ai_message_conversation_id",
        "ai_message",
        ["conversation_id"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index("ix_ai_message_conversation_id", table_name="ai_message")
    op.drop_table("ai_message")
    op.drop_index("ix_ai_conversation_user_lang_updated", table_name="ai_conversation")
    op.drop_index("ix_ai_conversation_user_id", table_name="ai_conversation")
    op.drop_table("ai_conversation")
