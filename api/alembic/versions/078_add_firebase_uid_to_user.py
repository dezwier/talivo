"""Add firebase_uid to user for Firebase Auth migration

Revision ID: 078_firebase_uid
Revises: 077_card_ready
Create Date: 2025-02-26

"""
import sqlalchemy as sa

from alembic import op

revision = '078_firebase_uid'
down_revision = '077_card_ready'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        'user',
        sa.Column('firebase_uid', sa.String(), nullable=True),
    )
    op.create_index(
        op.f('ix_user_firebase_uid'),
        'user',
        ['firebase_uid'],
        unique=True,
    )


def downgrade() -> None:
    op.drop_index(op.f('ix_user_firebase_uid'), table_name='user')
    op.drop_column('user', 'firebase_uid')
