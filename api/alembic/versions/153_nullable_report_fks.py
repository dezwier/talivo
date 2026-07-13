"""Make retained content report owner references nullable.

Revision ID: 153_nullable_report_fks
Revises: 152_drop_gb_usage_log
Create Date: 2026-07-13
"""

from alembic import op
import sqlalchemy as sa


revision = "153_nullable_report_fks"
down_revision = "152_drop_gb_usage_log"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.alter_column(
        "content_report",
        "owned_by_user_id",
        existing_type=sa.Integer(),
        nullable=True,
    )


def downgrade() -> None:
    op.alter_column(
        "content_report",
        "owned_by_user_id",
        existing_type=sa.Integer(),
        nullable=False,
    )
