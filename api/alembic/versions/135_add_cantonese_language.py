"""Add Cantonese (Hong Kong) language.

DB code `hk` (2-char limit); ISO 639-3 / Google TTS use `yue` / `yue-HK`.

Revision ID: 135_add_cantonese
Revises: 134_major_languages
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "135_add_cantonese"
down_revision = "134_major_languages"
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
        [{"code": "hk", "name": "Cantonese"}],
    )

    for script_code, is_default, is_pronunciation, learning_order in (
        ("latin_translit", False, False, 1),
        ("han_traditional", True, True, 2),
    ):
        op.execute(
            sa.text(
                """
                INSERT INTO language_script (
                    language_code, script_id, is_default, is_pronunciation, learning_order
                )
                SELECT 'hk', s.id, :is_default, :is_pronunciation, :learning_order
                FROM script AS s
                WHERE s.code = :script_code
                """
            ).bindparams(
                script_code=script_code,
                is_default=is_default,
                is_pronunciation=is_pronunciation,
                learning_order=learning_order,
            )
        )


def downgrade() -> None:
    op.execute("DELETE FROM language_script WHERE language_code = 'hk'")
    op.execute("DELETE FROM languages WHERE code = 'hk'")
