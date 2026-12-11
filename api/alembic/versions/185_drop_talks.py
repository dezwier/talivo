"""Talks is gone: drop its conversation tables and the communication skill XP.

Drops ai_message and ai_conversation (the Talks threads) and deletes user_skill_xp rows
for the "communication" skill, which only Talks fed. The downgrade recreates the tables
empty; the deleted threads and XP do not come back.

Revision ID: 185_drop_talks
Revises: 184_user_avatar
"""

import sqlalchemy as sa

from alembic import op

revision = "185_drop_talks"
down_revision = "184_user_avatar"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute("DELETE FROM user_skill_xp WHERE skill = 'communication'")
    op.drop_table("ai_message")
    op.drop_table("ai_conversation")


def downgrade() -> None:
    op.create_table(
        "ai_conversation",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("user.id"), nullable=False, index=True),
        sa.Column("language_code", sa.String(length=2), sa.ForeignKey("languages.code"), nullable=False),
        sa.Column("cefr_level", sa.String(length=2), nullable=False),
        sa.Column("title", sa.String(length=120), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
    )
    op.create_index(
        "ix_ai_conversation_user_lang_updated",
        "ai_conversation",
        ["user_id", "language_code", "updated_at"],
    )
    op.create_table(
        "ai_message",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column(
            "conversation_id",
            sa.Integer(),
            sa.ForeignKey("ai_conversation.id"),
            nullable=False,
            index=True,
        ),
        sa.Column("role", sa.String(length=16), nullable=False),
        sa.Column("text", sa.String(), nullable=False),
        sa.Column("modality", sa.String(length=16), nullable=False),
        sa.Column("seq", sa.Integer(), nullable=False),
        sa.Column("audio_mtime", sa.Integer(), nullable=True),
        sa.Column("word_count", sa.Integer(), nullable=False),
        sa.Column("correct_word_count", sa.Integer(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.UniqueConstraint("conversation_id", "seq", name="uq_ai_message_conversation_seq"),
    )
