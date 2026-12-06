"""Concept: delete null user_id, make user_id NOT NULL, drop columns

Revision ID: 045_concept_cleanup
Revises: 044_user_topic_interactions
Create Date: 2025-02-03 00:00:00.000000

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '045_concept_cleanup'
down_revision = '044_user_topic_interactions'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # 1. Delete concepts with no user_id (required before making user_id NOT NULL)
    op.execute(sa.text("DELETE FROM concept WHERE user_id IS NULL"))

    # 2. Make user_id NOT NULL
    op.alter_column(
        'concept',
        'user_id',
        existing_type=sa.Integer(),
        nullable=False,
    )

    # 3. Drop columns: is_phrase, part_of_speech, frequency_bucket, status, level
    op.drop_column('concept', 'is_phrase')
    op.drop_column('concept', 'part_of_speech')
    op.drop_column('concept', 'frequency_bucket')
    op.drop_column('concept', 'status')
    op.drop_column('concept', 'level')


def downgrade() -> None:
    # Re-add columns (nullable)
    op.add_column('concept', sa.Column('level', sa.String(length=2), nullable=True))
    op.add_column('concept', sa.Column('status', sa.Text(), nullable=True))
    op.add_column('concept', sa.Column('frequency_bucket', sa.Text(), nullable=True))
    op.add_column('concept', sa.Column('part_of_speech', sa.Text(), nullable=True))
    op.add_column('concept', sa.Column('is_phrase', sa.Boolean(), nullable=False, server_default='true'))

    # Make user_id nullable again
    op.alter_column(
        'concept',
        'user_id',
        existing_type=sa.Integer(),
        nullable=True,
    )
