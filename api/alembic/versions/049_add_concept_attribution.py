"""Add attribution column to concept table

Revision ID: 049_add_concept_attribution
Revises: 048_drop_concept_lat_lon
Create Date: 2025-02-09 00:00:00.000000

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '049_add_concept_attribution'
down_revision = '048_drop_concept_lat_lon'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column('concept', sa.Column('attribution', sa.Text(), nullable=True))
    # Migrate existing description into attribution
    op.execute(
        "UPDATE concept SET attribution = description "
        "WHERE description IS NOT NULL AND TRIM(description) != ''"
    )


def downgrade() -> None:
    op.drop_column('concept', 'attribution')
