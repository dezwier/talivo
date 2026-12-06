"""Drop latitude, longitude from concept table

Revision ID: 048_drop_concept_latitude_longitude
Revises: 047_add_concept_photo_metadata
Create Date: 2025-02-06 00:00:00.000000

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '048_drop_concept_lat_lon'
down_revision = '047_add_concept_photo_metadata'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_column('concept', 'longitude')
    op.drop_column('concept', 'latitude')


def downgrade() -> None:
    op.add_column('concept', sa.Column('latitude', sa.Float(), nullable=True))
    op.add_column('concept', sa.Column('longitude', sa.Float(), nullable=True))
