"""Add Elvish (Sindarin) language to languages table

Revision ID: 074_elvish
Revises: 073_dutch_flemish
Create Date: 2025-02-24

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '074_elvish'
down_revision = '073_dutch_flemish'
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
        [{'code': 'ev', 'name': 'Elvish (Sindarin)'}]
    )


def downgrade() -> None:
    op.execute("DELETE FROM languages WHERE code = 'ev'")
