"""Allow content reports without a retained owner.

Revision ID: 153_report_owner_null
Revises: 152_drop_gb_usage_log
Create Date: 2026-06-15
"""

from alembic import op
import sqlalchemy as sa


revision = "153_report_owner_null"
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
    op.execute(
        sa.text(
            """
            UPDATE content_report
            SET owned_by_user_id = reported_by_user_id
            WHERE owned_by_user_id IS NULL
            """
        )
    )
    op.alter_column(
        "content_report",
        "owned_by_user_id",
        existing_type=sa.Integer(),
        nullable=False,
    )
