"""Add Icelandic, Mandarin Chinese, Thai languages to languages table

Revision ID: 065_is_zh_th
Revises: 064_no_sv_fi
Create Date: 2025-02-22

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '065_is_zh_th'
down_revision = '064_no_sv_fi'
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
            {'code': 'is', 'name': 'Icelandic'},
            {'code': 'zh', 'name': 'Mandarin Chinese'},
            {'code': 'th', 'name': 'Thai'},
        ]
    )


def downgrade() -> None:
    op.execute("DELETE FROM languages WHERE code IN ('is', 'zh', 'th')")
