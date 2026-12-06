"""Add trophy_id to user_notification for trophy_awarded notifications

Revision ID: 087_notification_trophy_id
Revises: 086_drop_user_country
Create Date: 2025-02-27

"""
import sqlalchemy as sa

from alembic import op

revision = '087_notification_trophy_id'
down_revision = '086_drop_user_country'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        'user_notification',
        sa.Column('trophy_id', sa.Integer(), nullable=True),
    )
    op.create_foreign_key(
        op.f('fk_user_notification_trophy_id_trophy'),
        'user_notification',
        'trophy',
        ['trophy_id'],
        ['id'],
    )


def downgrade() -> None:
    op.drop_constraint(
        op.f('fk_user_notification_trophy_id_trophy'),
        'user_notification',
        type_='foreignkey',
    )
    op.drop_column('user_notification', 'trophy_id')
