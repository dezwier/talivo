"""Add batch_ready notification type and batch_count column

Revision ID: 080_batch_ready
Revises: 079_unlinked_providers
Create Date: 2025-02-26

"""
import sqlalchemy as sa

from alembic import op

revision = '080_batch_ready'
down_revision = '079_unlinked_providers'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        'user_notification',
        sa.Column('batch_count', sa.Integer(), nullable=True),
    )


def downgrade() -> None:
    op.drop_column('user_notification', 'batch_count')
