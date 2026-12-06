"""Add Romanian language to languages table

Revision ID: 068_ro
Revises: 067_pl_uk
Create Date: 2025-02-22

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '068_ro'
down_revision = '067_pl_uk'
branch_labels = None
depends_on = None


def upgrade() -> None:
    languages_table = sa.table(
        'languages',
        sa.column('code', sa.String),
        sa.column('name', sa.String)
    )
    op.bulk_insert(
        languages_table,
        [{'code': 'ro', 'name': 'Romanian'}]
    )


def downgrade() -> None:
    op.execute("DELETE FROM languages WHERE code = 'ro'")
