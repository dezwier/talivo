"""Add is_subscriber to user table

Revision ID: 051_is_subscriber
Revises: 050_user_auth_identity
Create Date: 2025-02-12

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '051_is_subscriber'
down_revision = '050_user_auth_identity'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column('user', sa.Column('is_subscriber', sa.Boolean(), nullable=False, server_default=sa.false()))
    op.execute("UPDATE \"user\" SET is_subscriber = true WHERE id = 1")


def downgrade() -> None:
    op.drop_column('user', 'is_subscriber')
