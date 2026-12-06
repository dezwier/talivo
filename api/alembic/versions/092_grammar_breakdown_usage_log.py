"""Grammar breakdown usage log for daily quota

Revision ID: 092_grammar_breakdown_usage_log
Revises: 091_grammar_breakdown
Create Date: 2025-03-04

"""
import sqlalchemy as sa

from alembic import op

revision = '092_grammar_breakdown_usage_log'
down_revision = '091_grammar_breakdown'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        'grammar_breakdown_usage_log',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.Integer(), nullable=False),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['user.id']),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index(
        op.f('ix_grammar_breakdown_usage_log_user_id'),
        'grammar_breakdown_usage_log',
        ['user_id'],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(
        op.f('ix_grammar_breakdown_usage_log_user_id'),
        table_name='grammar_breakdown_usage_log',
    )
    op.drop_table('grammar_breakdown_usage_log')
