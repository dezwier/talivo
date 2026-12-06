"""Add Polish, Ukrainian languages to languages table

Revision ID: 067_pl_uk
Revises: 066_da_el
Create Date: 2025-02-22

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '067_pl_uk'
down_revision = '066_da_el'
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
        [
            {'code': 'pl', 'name': 'Polish'},
            {'code': 'uk', 'name': 'Ukrainian'},
        ]
    )


def downgrade() -> None:
    op.execute("DELETE FROM languages WHERE code IN ('pl', 'uk')")
