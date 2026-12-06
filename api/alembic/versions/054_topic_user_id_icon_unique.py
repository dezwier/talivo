"""Topic (created_by_user_id, icon) unique constraint

Revision ID: 054_topic_user_id_icon_unique
Revises: 053_concept_creation_log
Create Date: 2025-02-12

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '054_topic_user_id_icon_unique'
down_revision = '053_concept_creation_log'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Unique (created_by_user_id, icon) when icon is not null.
    # Multiple topics with null icon per user are allowed.
    op.create_index(
        'uq_topic_created_by_user_id_icon',
        'topic',
        ['created_by_user_id', 'icon'],
        unique=True,
        postgresql_where=sa.text('icon IS NOT NULL'),
    )


def downgrade() -> None:
    op.drop_index('uq_topic_created_by_user_id_icon', table_name='topic')
