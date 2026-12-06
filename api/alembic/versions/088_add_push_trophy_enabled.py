"""Add push_trophy_enabled to user

Revision ID: 088_push_trophy_enabled
Revises: 087_notification_trophy_id
Create Date: 2025-03-01

"""
import sqlalchemy as sa

from alembic import op

revision = '088_push_trophy_enabled'
down_revision = '087_notification_trophy_id'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        'user',
        sa.Column('push_trophy_enabled', sa.Boolean(), nullable=False, server_default=sa.false()),
    )


def downgrade() -> None:
    op.drop_column('user', 'push_trophy_enabled')
