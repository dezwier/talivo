"""Cards due notification: nullable topic_id/actor_user_id, last_due_notification_sent_at on user

Revision ID: 076_cards_due
Revises: 075_push_prefs
Create Date: 2025-02-26

"""
import sqlalchemy as sa

from alembic import op

revision = '076_cards_due'
down_revision = '075_push_prefs'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Make user_notification.topic_id and actor_user_id nullable (for cards_due type)
    op.alter_column(
        'user_notification',
        'topic_id',
        existing_type=sa.Integer(),
        nullable=True,
    )
    op.alter_column(
        'user_notification',
        'actor_user_id',
        existing_type=sa.Integer(),
        nullable=True,
    )
    op.add_column('user', sa.Column('last_due_notification_sent_at', sa.DateTime(), nullable=True))


def downgrade() -> None:
    op.drop_column('user', 'last_due_notification_sent_at')
    op.alter_column(
        'user_notification',
        'topic_id',
        existing_type=sa.Integer(),
        nullable=False,
    )
    op.alter_column(
        'user_notification',
        'actor_user_id',
        existing_type=sa.Integer(),
        nullable=False,
    )
