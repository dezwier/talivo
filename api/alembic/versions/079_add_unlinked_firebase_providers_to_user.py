"""Add unlinked_firebase_providers to user (block Firebase login with unlinked provider)

Revision ID: 079_unlinked_providers
Revises: 078_firebase_uid
Create Date: 2025-02-26

"""
import sqlalchemy as sa

from alembic import op

revision = '079_unlinked_providers'
down_revision = '078_firebase_uid'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        'user',
        sa.Column('unlinked_firebase_providers', sa.String(), nullable=True),
    )


def downgrade() -> None:
    op.drop_column('user', 'unlinked_firebase_providers')
