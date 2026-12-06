"""Add Latvian and Estonian languages to languages table

Revision ID: 059_add_lv_ee
Revises: 058_topic_owner_in_user_topic
Create Date: 2025-02-20

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic (version_num column is varchar(32)).
revision = '059_add_lv_ee'
down_revision = '058_topic_owner_in_user_topic'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Insert Latvian and Estonian into the languages table
    languages_table = sa.table(
        'languages',
        sa.column('code', sa.String),
        sa.column('name', sa.String)
    )

    op.bulk_insert(
        languages_table,
        [
            {'code': 'lv', 'name': 'Latvian'},
            {'code': 'ee', 'name': 'Estonian'},
        ]
    )


def downgrade() -> None:
    # Remove Latvian and Estonian from the languages table
    op.execute("DELETE FROM languages WHERE code IN ('lv', 'ee')")
