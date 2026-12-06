"""AI image/caption usage log for daily quota

Revision ID: 129_ai_caption_usage_log
Revises: 128_allow_practice_lesson_kind
Create Date: 2026-05-15

"""
import sqlalchemy as sa

from alembic import op

revision = "129_ai_caption_usage_log"
down_revision = "128_allow_practice_lesson_kind"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "ai_image_caption_usage_log",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["user.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        op.f("ix_ai_image_caption_usage_log_user_id"),
        "ai_image_caption_usage_log",
        ["user_id"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(
        op.f("ix_ai_image_caption_usage_log_user_id"),
        table_name="ai_image_caption_usage_log",
    )
    op.drop_table("ai_image_caption_usage_log")
