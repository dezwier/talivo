"""Add photo_created_at, latitude, longitude to concept table

Revision ID: 047_add_concept_photo_metadata
Revises: 046_remove_leitner
Create Date: 2025-02-04 00:00:00.000000

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '047_add_concept_photo_metadata'
down_revision = '046_remove_leitner'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column('concept', sa.Column('photo_created_at', sa.DateTime(), nullable=True))
    op.add_column('concept', sa.Column('latitude', sa.Float(), nullable=True))
    op.add_column('concept', sa.Column('longitude', sa.Float(), nullable=True))


def downgrade() -> None:
    op.drop_column('concept', 'longitude')
    op.drop_column('concept', 'latitude')
    op.drop_column('concept', 'photo_created_at')
