"""Add Norwegian, Swedish, Finnish languages to languages table

Revision ID: 064_no_sv_fi
Revises: 063_add_hindi
Create Date: 2025-02-22

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '064_no_sv_fi'
down_revision = '063_add_hindi'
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
            {'code': 'no', 'name': 'Norwegian'},
            {'code': 'sv', 'name': 'Swedish'},
            {'code': 'fi', 'name': 'Finnish'},
        ]
    )


def downgrade() -> None:
    op.execute("DELETE FROM languages WHERE code IN ('no', 'sv', 'fi')")
