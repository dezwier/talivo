"""Add user country and denormalized trophy counts

Revision ID: 082_user_country_trophy
Revises: 081_flashcard_export_log
Create Date: 2025-02-27

"""
import sqlalchemy as sa

from alembic import op

revision = '082_user_country_trophy'
down_revision = '081_flashcard_export_log'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column('user', sa.Column('country', sa.String(length=2), nullable=True))
    op.create_index(op.f('ix_user_country'), 'user', ['country'], unique=False)
    op.add_column('user', sa.Column('trophy_write_count', sa.Integer(), nullable=False, server_default='0'))
    op.add_column('user', sa.Column('trophy_learn_count', sa.Integer(), nullable=False, server_default='0'))
    op.add_column('user', sa.Column('trophy_graduate_count', sa.Integer(), nullable=False, server_default='0'))


def downgrade() -> None:
    op.drop_column('user', 'trophy_graduate_count')
    op.drop_column('user', 'trophy_learn_count')
    op.drop_column('user', 'trophy_write_count')
    op.drop_index(op.f('ix_user_country'), table_name='user')
    op.drop_column('user', 'country')
