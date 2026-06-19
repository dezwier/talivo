"""Allow content reports for retained orphaned concepts.

Revision ID: 153_cr_owner_nullable
Revises: 152_drop_gb_usage_log
Create Date: 2026-06-19
"""

from alembic import op
import sqlalchemy as sa


revision = "153_cr_owner_nullable"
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
    op.execute(sa.text("DELETE FROM content_report WHERE owned_by_user_id IS NULL"))
    op.alter_column(
        "content_report",
        "owned_by_user_id",
        existing_type=sa.Integer(),
        nullable=False,
    )
