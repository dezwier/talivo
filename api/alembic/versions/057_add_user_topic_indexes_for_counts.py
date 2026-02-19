"""Add user_topic indexes for topic list count queries

Revision ID: 057_user_topic_count_indexes
Revises: 056_drop_image_audio_url
Create Date: 2025-02-19

"""
from alembic import op

# revision identifiers, used by Alembic.
revision = '057_user_topic_count_indexes'
down_revision = '056_drop_image_audio_url'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Indexes to speed up bulk count-by-topic queries (liked, subscribed, shared)
    op.create_index(
        'ix_user_topic_topic_id_liked',
        'user_topic',
        ['topic_id', 'liked'],
    )
    op.create_index(
        'ix_user_topic_topic_id_subscribed',
        'user_topic',
        ['topic_id', 'subscribed'],
    )
    op.create_index(
        'ix_user_topic_topic_id_shared',
        'user_topic',
        ['topic_id', 'shared'],
    )


def downgrade() -> None:
    op.drop_index('ix_user_topic_topic_id_shared', table_name='user_topic')
    op.drop_index('ix_user_topic_topic_id_subscribed', table_name='user_topic')
    op.drop_index('ix_user_topic_topic_id_liked', table_name='user_topic')
