"""Allow content reports to outlive user deletion.

Revision ID: 153_report_user_fks_null
Revises: 152_drop_gb_usage_log
Create Date: 2026-06-13
"""

from alembic import op
import sqlalchemy as sa


revision = "153_report_user_fks_null"
down_revision = "152_drop_gb_usage_log"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.alter_column(
        "content_report",
        "reported_by_user_id",
        existing_type=sa.Integer(),
        nullable=True,
    )
    op.alter_column(
        "content_report",
        "owned_by_user_id",
        existing_type=sa.Integer(),
        nullable=True,
    )


def downgrade() -> None:
    op.execute(
        """
        DELETE FROM content_report
        WHERE reported_by_user_id IS NULL
           OR owned_by_user_id IS NULL
        """
    )
    op.alter_column(
        "content_report",
        "owned_by_user_id",
        existing_type=sa.Integer(),
        nullable=False,
    )
    op.alter_column(
        "content_report",
        "reported_by_user_id",
        existing_type=sa.Integer(),
        nullable=False,
    )
