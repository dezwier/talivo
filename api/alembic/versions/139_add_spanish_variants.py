"""Rename Spanish to Spanish (Spain) and add Spanish (Latin America).

Revision ID: 139_spanish_variants
Revises: 138_us_nd_variants
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "139_spanish_variants"
down_revision = "138_us_nd_variants"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(
        sa.text("UPDATE languages SET name = 'Spanish (Spain)' WHERE code = 'es'")
    )

    languages_table = sa.table(
        "languages",
        sa.column("code", sa.String),
        sa.column("name", sa.String),
        sa.column("has_gender", sa.Boolean),
        sa.column("has_multiple_articles", sa.Boolean),
    )
    op.bulk_insert(
        languages_table,
        [
            {
                "code": "xl",
                "name": "Spanish (Latin America)",
                "has_gender": True,
                "has_multiple_articles": True,
            },
        ],
    )

    op.execute(
        """
        INSERT INTO language_script (
            language_code, script_id, is_default, is_pronunciation, learning_order
        )
        SELECT 'xl', s.id, TRUE, TRUE, 1
        FROM script AS s
        WHERE s.code = 'latin'
        """
    )


def downgrade() -> None:
    op.execute("DELETE FROM language_script WHERE language_code = 'xl'")
    op.execute("DELETE FROM languages WHERE code = 'xl'")
    op.execute(
        sa.text("UPDATE languages SET name = 'Spanish' WHERE code = 'es'")
    )
