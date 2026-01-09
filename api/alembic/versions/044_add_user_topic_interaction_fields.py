"""Add user topic interaction fields

Revision ID: 044_user_topic_interactions
Revises: 043_add_daily_goal_to_user
Create Date: 2025-01-02 00:00:00.000000

"""
from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision = '044_user_topic_interactions'
down_revision = '043_add_daily_goal_to_user'
branch_labels = None
depends_on = None


def upgrade() -> None:
    """Add liked, subscribed, shared fields to user_topic and remove liked from topic."""
    # Add interaction fields to user_topic table
    op.add_column('user_topic', sa.Column('liked', sa.Boolean(), nullable=False, server_default='false'))
    op.add_column('user_topic', sa.Column('subscribed', sa.Boolean(), nullable=False, server_default='false'))
    op.add_column('user_topic', sa.Column('shared', sa.Boolean(), nullable=False, server_default='false'))
    
    # Remove liked column from topic table
    op.drop_column('topic', 'liked')


def downgrade() -> None:
    """Remove interaction fields from user_topic and restore liked to topic."""
    # Restore liked column to topic table
    op.add_column('topic', sa.Column('liked', sa.Integer(), nullable=False, server_default='0'))
    
    # Remove interaction fields from user_topic table
    op.drop_column('user_topic', 'shared')
    op.drop_column('user_topic', 'subscribed')
    op.drop_column('user_topic', 'liked')

