"""Create trophy table for leaderboard trophies (top 3 per country per category per period)

Revision ID: 084_trophy_table
Revises: 083_user_lemma_graduated_at
Create Date: 2025-02-27

"""
import sqlalchemy as sa

from alembic import op

revision = '084_trophy_table'
down_revision = '083_user_lemma_graduated_at'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        'trophy',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.Integer(), nullable=False),
        sa.Column('category', sa.String(length=32), nullable=False),
        sa.Column('period_type', sa.String(length=32), nullable=False),
        sa.Column('period_start', sa.DateTime(), nullable=False),
        sa.Column('rank', sa.Integer(), nullable=False),
        sa.Column('country', sa.String(length=2), nullable=True),
        sa.ForeignKeyConstraint(['user_id'], ['user.id']),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('user_id', 'category', 'period_type', 'period_start', name='uq_trophy_user_category_period'),
    )
    op.create_index(op.f('ix_trophy_user_id'), 'trophy', ['user_id'], unique=False)
    op.create_index(op.f('ix_trophy_category'), 'trophy', ['category'], unique=False)
    op.create_index(op.f('ix_trophy_period_type'), 'trophy', ['period_type'], unique=False)
    op.create_index(op.f('ix_trophy_period_start'), 'trophy', ['period_start'], unique=False)


def downgrade() -> None:
    op.drop_index(op.f('ix_trophy_period_start'), table_name='trophy')
    op.drop_index(op.f('ix_trophy_period_type'), table_name='trophy')
    op.drop_index(op.f('ix_trophy_category'), table_name='trophy')
    op.drop_index(op.f('ix_trophy_user_id'), table_name='trophy')
    op.drop_table('trophy')
