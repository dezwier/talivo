"""Flashcard exports run as background jobs: one flashcard_export row per export.

The row keeps the request (concept ids, options) and, once the worker printed it, the PDF's
storage key, size and expiry, so the user's past exports can be listed and downloaded again.

Revision ID: 192_flashcard_export
Revises: 191_user_notification_index
"""

import sqlalchemy as sa

from alembic import op

revision = "192_flashcard_export"
down_revision = "191_user_notification_index"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "flashcard_export",
        sa.Column("id", sa.String(length=36), primary_key=True),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("user.id"), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("job_id", sa.String(length=36), nullable=True),
        sa.Column("concept_ids", sa.JSON(), nullable=False),
        sa.Column("options", sa.JSON(), nullable=False),
        sa.Column("card_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("printed_count", sa.Integer(), nullable=True),
        sa.Column("file_key", sa.String(length=255), nullable=True),
        sa.Column("file_size", sa.Integer(), nullable=True),
        sa.Column("page_count", sa.Integer(), nullable=True),
        sa.Column("finished_at", sa.DateTime(), nullable=True),
        sa.Column("error", sa.String(length=500), nullable=True),
        sa.Column("expires_at", sa.DateTime(), nullable=True),
        sa.Column("file_deleted_at", sa.DateTime(), nullable=True),
        sa.Column("quota_log_id", sa.Integer(), nullable=True),
    )
    op.create_index("ix_flashcard_export_user_id", "flashcard_export", ["user_id"])


def downgrade() -> None:
    op.drop_index("ix_flashcard_export_user_id", table_name="flashcard_export")
    op.drop_table("flashcard_export")
