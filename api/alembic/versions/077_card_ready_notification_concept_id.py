"""Add concept_id to user_notification for card_ready type

Revision ID: 077_card_ready
Revises: 076_cards_due
Create Date: 2025-02-26

"""
import sqlalchemy as sa

from alembic import op

revision = '077_card_ready'
down_revision = '076_cards_due'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        'user_notification',
        sa.Column('concept_id', sa.Integer(), sa.ForeignKey('concept.id'), nullable=True),
    )


def downgrade() -> None:
    op.drop_column('user_notification', 'concept_id')
