"""Add Armenian, Georgian, Basque, Central Asian, Tibetan, Interlingua, Latin.

Revision ID: 145_caucasus_central_asia
Revises: 144_tier_languages
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "145_caucasus_central_asia"
down_revision = "144_tier_languages"
branch_labels = None
depends_on = None

NEW_LANGUAGES = [
    {"code": "hy", "name": "Armenian", "has_gender": True, "has_multiple_articles": False},
    {"code": "ka", "name": "Georgian", "has_gender": False, "has_multiple_articles": False},
    {"code": "eu", "name": "Basque", "has_gender": False, "has_multiple_articles": False},
    {"code": "tg", "name": "Tajik", "has_gender": False, "has_multiple_articles": False},
    {"code": "ky", "name": "Kyrgyz", "has_gender": False, "has_multiple_articles": False},
    {"code": "tk", "name": "Turkmen", "has_gender": False, "has_multiple_articles": False},
    {"code": "bo", "name": "Tibetan", "has_gender": False, "has_multiple_articles": False},
    {"code": "ia", "name": "Interlingua", "has_gender": False, "has_multiple_articles": False},
    {"code": "la", "name": "Latin", "has_gender": True, "has_multiple_articles": False},
]

LANGUAGE_SCRIPT_ROWS = [
    ("hy", "latin_translit", False, False, 1),
    ("hy", "armenian", True, True, 2),
    ("ka", "latin_translit", False, False, 1),
    ("ka", "georgian", True, True, 2),
    ("eu", "latin", True, True, 1),
    ("tg", "latin_translit", False, False, 1),
    ("tg", "cyrillic", True, True, 2),
    ("ky", "latin_translit", False, False, 1),
    ("ky", "cyrillic", True, True, 2),
    ("tk", "latin", True, True, 1),
    ("bo", "latin_translit", False, False, 1),
    ("bo", "tibetan", True, True, 2),
    ("ia", "latin", True, True, 1),
    ("la", "latin", True, True, 1),
]

NEW_LANGUAGE_CODES = tuple(lang["code"] for lang in NEW_LANGUAGES)


def upgrade() -> None:
    op.execute(
        sa.text(
            """
            INSERT INTO script (id, code, name, type, learning_font_size, show_in_app)
            VALUES (103, 'tibetan', 'Tibetan', 'abugida', 1.35, TRUE)
            ON CONFLICT (code) DO NOTHING
            """
        )
    )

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
    codes_csv = ", ".join(f"'{code}'" for code in NEW_LANGUAGE_CODES)
    op.execute(f"DELETE FROM language_script WHERE language_code IN ({codes_csv})")
    op.execute(f"DELETE FROM languages WHERE code IN ({codes_csv})")
    op.execute(
        sa.text(
            """
            DELETE FROM script AS s
            WHERE s.code = 'tibetan'
              AND NOT EXISTS (SELECT 1 FROM language_script ls WHERE ls.script_id = s.id)
            """
        )
    )
