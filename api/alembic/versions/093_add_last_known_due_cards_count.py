"""Add last_known_due_cards_count to user for 9→10 notification detection

Revision ID: 093_last_known_due_cards
Revises: 092_grammar_breakdown_usage_log
Create Date: 2025-03-04

"""
import sqlalchemy as sa

from alembic import op

revision = '093_last_known_due_cards'
down_revision = '092_grammar_breakdown_usage_log'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column('user', sa.Column('last_known_due_cards_count', sa.Integer(), nullable=True))


def downgrade() -> None:
    op.drop_column('user', 'last_known_due_cards_count')
