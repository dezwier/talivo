"""Add daily_goal field to user table

Revision ID: 043_add_daily_goal_to_user
Revises: 042_fix_lemma_uniqueness_trigger
Create Date: 2025-01-01 00:00:00.000000

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '043_add_daily_goal_to_user'
down_revision = '042_fix_lemma_uniqueness_trigger'
branch_labels = None
depends_on = None


def upgrade() -> None:
    """Add daily_goal column to user table with default value of 15."""
    # Add daily_goal column (non-nullable with default)
    # server_default will automatically set all existing rows to 15
    op.add_column('user', sa.Column('daily_goal', sa.Integer(), nullable=False, server_default='15'))


def downgrade() -> None:
    """Remove daily_goal column from user table."""
    op.drop_column('user', 'daily_goal')

