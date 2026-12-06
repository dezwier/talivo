"""Add timezone to user table (IANA e.g. Europe/Brussels for daily quota)

Revision ID: 052_timezone
Revises: 051_is_subscriber
Create Date: 2025-02-12

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '052_timezone'
down_revision = '051_is_subscriber'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column('user', sa.Column('timezone', sa.String(length=64), nullable=True))


def downgrade() -> None:
    op.drop_column('user', 'timezone')
