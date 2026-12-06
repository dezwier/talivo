"""Add Hindi language to languages table

Revision ID: 063_add_hindi
Revises: 062_add_turkish
Create Date: 2025-02-22

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '063_add_hindi'
down_revision = '062_add_turkish'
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
        [{'code': 'hi', 'name': 'Hindi'}]
    )


def downgrade() -> None:
    op.execute("DELETE FROM languages WHERE code = 'hi'")
