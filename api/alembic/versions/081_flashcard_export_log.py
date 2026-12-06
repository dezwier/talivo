"""Flashcard export log for weekly quota

Revision ID: 081_flashcard_export_log
Revises: 080_batch_ready
Create Date: 2025-02-27

"""
import sqlalchemy as sa

from alembic import op

revision = '081_flashcard_export_log'
down_revision = '080_batch_ready'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        'flashcard_export_log',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.Integer(), nullable=False),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['user.id']),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index(
        op.f('ix_flashcard_export_log_user_id'),
        'flashcard_export_log',
        ['user_id'],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(
        op.f('ix_flashcard_export_log_user_id'),
        table_name='flashcard_export_log',
    )
    op.drop_table('flashcard_export_log')
