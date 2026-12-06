"""Add user_skill_xp and user_language_progress for XP levels and CEFR latch.

Revision ID: 173_user_skill_xp
Revises: 172_ai_message_words
Create Date: 2026-09-06
"""
import sqlalchemy as sa

from alembic import op

# pylint: disable=no-member

revision = "173_user_skill_xp"
down_revision = "172_ai_message_words"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "user_skill_xp",
        sa.Column("id", sa.Integer(), primary_key=True, nullable=False),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("user.id"), nullable=False),
        sa.Column(
            "language_code",
            sa.String(length=2),
            sa.ForeignKey("languages.code"),
            nullable=False,
        ),
        sa.Column("skill", sa.String(length=32), nullable=False),
        sa.Column("xp", sa.BigInteger(), nullable=False, server_default="0"),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
    )
    op.create_index("ix_user_skill_xp_user_id", "user_skill_xp", ["user_id"])
    op.create_index(
        "ix_user_skill_xp_language_code", "user_skill_xp", ["language_code"]
    )
    op.create_index("ix_user_skill_xp_skill", "user_skill_xp", ["skill"])
    op.create_unique_constraint(
        "uq_user_skill_xp_user_lang_skill",
        "user_skill_xp",
        ["user_id", "language_code", "skill"],
    )

    op.create_table(
        "user_language_progress",
        sa.Column("id", sa.Integer(), primary_key=True, nullable=False),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("user.id"), nullable=False),
        sa.Column(
            "language_code",
            sa.String(length=2),
            sa.ForeignKey("languages.code"),
            nullable=False,
        ),
        sa.Column("cefr_level", sa.String(length=4), nullable=True),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
    )
    op.create_index(
        "ix_user_language_progress_user_id", "user_language_progress", ["user_id"]
    )
    op.create_index(
        "ix_user_language_progress_language_code",
        "user_language_progress",
        ["language_code"],
    )
    op.create_unique_constraint(
        "uq_user_language_progress_user_lang",
        "user_language_progress",
        ["user_id", "language_code"],
    )


def downgrade() -> None:
    op.drop_table("user_language_progress")
    op.drop_table("user_skill_xp")
