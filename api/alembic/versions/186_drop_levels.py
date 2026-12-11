"""Levels are gone: drop skill XP, the latched CEFR level and their settings.

Drops user_skill_xp (vocabulary / theory XP and levels) and user_language_progress (the
overall CEFR level per learning language), and deletes the xp_rewards and cefr_milestones
admin settings. The downgrade recreates the tables empty; the XP and levels do not come back.

Revision ID: 186_drop_levels
Revises: 185_drop_talks
"""

import sqlalchemy as sa

from alembic import op

revision = "186_drop_levels"
down_revision = "185_drop_talks"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_table("user_skill_xp")
    op.drop_table("user_language_progress")
    op.execute("DELETE FROM lfd_config_history WHERE key IN ('xp_rewards', 'cefr_milestones')")
    op.execute("DELETE FROM lfd_config WHERE key IN ('xp_rewards', 'cefr_milestones')")


def downgrade() -> None:
    op.create_table(
        "user_language_progress",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("user.id"), nullable=False, index=True),
        sa.Column("language_code", sa.String(length=2), sa.ForeignKey("languages.code"), nullable=False, index=True),
        sa.Column("cefr_level", sa.String(length=4), nullable=True),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.UniqueConstraint("user_id", "language_code", name="uq_user_language_progress_user_lang"),
    )
    op.create_table(
        "user_skill_xp",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("user.id"), nullable=False, index=True),
        sa.Column("language_code", sa.String(length=2), sa.ForeignKey("languages.code"), nullable=False, index=True),
        sa.Column("skill", sa.String(length=32), nullable=False, index=True),
        sa.Column("xp", sa.Integer(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.UniqueConstraint("user_id", "language_code", "skill", name="uq_user_skill_xp_user_lang_skill"),
    )
