"""Add Danish, Greek languages to languages table

Revision ID: 066_da_el
Revises: 065_is_zh_th
Create Date: 2025-02-22

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '066_da_el'
down_revision = '065_is_zh_th'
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
            {'code': 'da', 'name': 'Danish'},
            {'code': 'el', 'name': 'Greek'},
        ]
    )


def downgrade() -> None:
    op.execute("DELETE FROM languages WHERE code IN ('da', 'el')")
