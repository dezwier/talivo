"""app_setting table for platform configuration overrides

Revision ID: 151_app_setting
Revises: 150_admin_cron_run
Create Date: 2026-05-22
"""

import sqlalchemy as sa

from alembic import op

revision = "151_app_setting"
down_revision = "150_admin_cron_run"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "app_setting",
        sa.Column("key", sa.String(length=64), nullable=False),
        sa.Column("value_json", sa.Text(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.Column("updated_by_user_id", sa.Integer(), nullable=True),
        sa.ForeignKeyConstraint(["updated_by_user_id"], ["user.id"]),
        sa.PrimaryKeyConstraint("key"),
    )


def downgrade() -> None:
    op.drop_table("app_setting")
