"""Add Russian and Hebrew languages.

Revision ID: 143_russian_hebrew
Revises: 142_sr_latin_only
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "143_russian_hebrew"
down_revision = "142_sr_latin_only"
branch_labels = None
depends_on = None

NEW_LANGUAGES = [
    {
        "code": "ru",
        "name": "Russian",
        "has_gender": True,
        "has_multiple_articles": False,
    },
    {
        "code": "he",
        "name": "Hebrew",
        "has_gender": True,
        "has_multiple_articles": False,
    },
]

LANGUAGE_SCRIPT_ROWS = [
    ("ru", "latin_translit", False, False, 1),
    ("ru", "cyrillic", True, True, 2),
    ("he", "latin_translit", False, False, 1),
    ("he", "hebrew", True, True, 2),
]


def upgrade() -> None:
    languages_table = sa.table(
        "languages",
        sa.column("code", sa.String),
        sa.column("name", sa.String),
        sa.column("has_gender", sa.Boolean),
        sa.column("has_multiple_articles", sa.Boolean),
    )
    op.bulk_insert(languages_table, NEW_LANGUAGES)

    for language_code, script_code, is_default, is_pronunciation, learning_order in (
        LANGUAGE_SCRIPT_ROWS
    ):
        op.execute(
            sa.text(
                """
                INSERT INTO language_script (
                    language_code, script_id, is_default, is_pronunciation, learning_order
                )
                SELECT :language_code, s.id, :is_default, :is_pronunciation, :learning_order
                FROM script AS s
                WHERE s.code = :script_code
                """
            ).bindparams(
                language_code=language_code,
                script_code=script_code,
                is_default=is_default,
                is_pronunciation=is_pronunciation,
                learning_order=learning_order,
            )
        )


def downgrade() -> None:
    op.execute("DELETE FROM language_script WHERE language_code IN ('ru', 'he')")
    op.execute("DELETE FROM languages WHERE code IN ('ru', 'he')")
