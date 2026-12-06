"""Add English (American) and Dutch (Netherlands).

Revision ID: 138_us_nd_variants
Revises: 137_african_langs
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "138_us_nd_variants"
down_revision = "137_african_langs"
branch_labels = None
depends_on = None


def upgrade() -> None:
    languages_table = sa.table(
        "languages",
        sa.column("code", sa.String),
        sa.column("name", sa.String),
    )
    op.bulk_insert(
        languages_table,
        [
            {"code": "us", "name": "English (American)"},
            {"code": "nd", "name": "Dutch (Netherlands)"},
        ],
    )

    for language_code in ("us", "nd"):
        op.execute(
            sa.text(
                """
                INSERT INTO language_script (
                    language_code, script_id, is_default, is_pronunciation, learning_order
                )
                SELECT :language_code, s.id, TRUE, TRUE, 1
                FROM script AS s
                WHERE s.code = 'latin'
                """
            ).bindparams(language_code=language_code)
        )


def downgrade() -> None:
    op.execute("DELETE FROM language_script WHERE language_code IN ('us', 'nd')")
    op.execute("DELETE FROM languages WHERE code IN ('us', 'nd')")
