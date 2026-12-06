"""Add Korean, Indonesian, Vietnamese, and other major languages.

Revision ID: 134_major_languages
Revises: 133_add_esperanto
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "134_major_languages"
down_revision = "133_add_esperanto"
branch_labels = None
depends_on = None

NEW_LANGUAGES = [
    {"code": "ko", "name": "Korean"},
    {"code": "id", "name": "Indonesian"},
    {"code": "vi", "name": "Vietnamese"},
    {"code": "bn", "name": "Bengali"},
    {"code": "ur", "name": "Urdu"},
    {"code": "fa", "name": "Persian"},
    {"code": "sw", "name": "Swahili"},
    {"code": "te", "name": "Telugu"},
    {"code": "mr", "name": "Marathi"},
    {"code": "ta", "name": "Tamil"},
    {"code": "tl", "name": "Filipino"},
    {"code": "ms", "name": "Malay"},
    {"code": "gu", "name": "Gujarati"},
    {"code": "ca", "name": "Catalan"},
    {"code": "cs", "name": "Czech"},
    {"code": "hu", "name": "Hungarian"},
]

# (language_code, script_code, is_default, is_pronunciation, learning_order)
LANGUAGE_SCRIPT_ROWS = [
    ("ko", "latin_translit", False, False, 1),
    ("ko", "hangul", True, True, 2),
    ("id", "latin", True, True, 1),
    ("vi", "latin", True, True, 1),
    ("bn", "latin_translit", False, False, 1),
    ("bn", "bengali", True, True, 2),
    ("ur", "latin_translit", False, False, 1),
    ("ur", "arabic", True, True, 2),
    ("fa", "latin_translit", False, False, 1),
    ("fa", "arabic", True, True, 2),
    ("sw", "latin", True, True, 1),
    ("te", "latin_translit", False, False, 1),
    ("te", "telugu", True, True, 2),
    ("mr", "latin_translit", False, False, 1),
    ("mr", "devanagari", True, True, 2),
    ("ta", "latin_translit", False, False, 1),
    ("ta", "tamil", True, True, 2),
    ("tl", "latin", True, True, 1),
    ("ms", "latin", True, True, 1),
    ("gu", "latin_translit", False, False, 1),
    ("gu", "gujarati", True, True, 2),
    ("ca", "latin", True, True, 1),
    ("cs", "latin", True, True, 1),
    ("hu", "latin", True, True, 1),
]

NEW_LANGUAGE_CODES = tuple(lang["code"] for lang in NEW_LANGUAGES)


def upgrade() -> None:
    languages_table = sa.table(
        "languages",
        sa.column("code", sa.String),
        sa.column("name", sa.String),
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
