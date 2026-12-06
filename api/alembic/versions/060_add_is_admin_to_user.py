"""Add is_admin to user table

Revision ID: 060_is_admin
Revises: 059_add_lv_ee
Create Date: 2025-02-20

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '060_is_admin'
down_revision = '059_add_lv_ee'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column('user', sa.Column('is_admin', sa.Boolean(), nullable=False, server_default=sa.false()))
    op.execute('UPDATE "user" SET is_admin = true WHERE id = 7')


def downgrade() -> None:
    op.drop_column('user', 'is_admin')
