"""Add topic share request lifecycle and sharing push pref

Revision ID: 109_topic_share_req_pref
Revises: 108_push_trophy_default_true
Create Date: 2026-04-07
"""

from alembic import op
import sqlalchemy as sa


revision = "109_topic_share_req_pref"
down_revision = "108_push_trophy_default_true"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "user_topic",
        sa.Column("share_status", sa.String(), nullable=False, server_default="none"),
    )
    op.add_column(
        "user_topic",
        sa.Column("share_requested_by_user_id", sa.Integer(), nullable=True),
    )
    op.add_column(
        "user_topic",
        sa.Column("share_requested_at", sa.DateTime(), nullable=True),
    )
    op.add_column(
        "user_topic",
        sa.Column("share_responded_at", sa.DateTime(), nullable=True),
    )
    op.create_foreign_key(
        "fk_user_topic_share_requested_by_user_id_user",
        "user_topic",
        "user",
        ["share_requested_by_user_id"],
        ["id"],
    )
    op.add_column(
        "user",
        sa.Column("push_sharing_enabled", sa.Boolean(), nullable=False, server_default=sa.true()),
    )


def downgrade() -> None:
    op.drop_column("user", "push_sharing_enabled")
    op.drop_constraint(
        "fk_user_topic_share_requested_by_user_id_user",
        "user_topic",
        type_="foreignkey",
    )
    op.drop_column("user_topic", "share_responded_at")
    op.drop_column("user_topic", "share_requested_at")
    op.drop_column("user_topic", "share_requested_by_user_id")
    op.drop_column("user_topic", "share_status")
