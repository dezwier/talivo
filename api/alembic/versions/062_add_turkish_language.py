"""Add Turkish language to languages table

Revision ID: 062_add_turkish
Revises: 061_english_british
Create Date: 2025-02-22

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '062_add_turkish'
down_revision = '061_english_british'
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
        [{'code': 'tr', 'name': 'Turkish'}]
    )


def downgrade() -> None:
    op.execute("DELETE FROM languages WHERE code = 'tr'")
