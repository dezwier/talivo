"""Add Wu, Punjabi, Burmese, Khmer, Nepali, Afrikaans, Sinhala, and EU languages.

Revision ID: 136_regional_langs
Revises: 135_add_cantonese
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "136_regional_langs"
down_revision = "135_add_cantonese"
branch_labels = None
depends_on = None

NEW_LANGUAGES = [
    {"code": "wu", "name": "Wu (Shanghainese)"},
    {"code": "pa", "name": "Punjabi"},
    {"code": "my", "name": "Burmese"},
    {"code": "km", "name": "Khmer"},
    {"code": "ne", "name": "Nepali"},
    {"code": "af", "name": "Afrikaans"},
    {"code": "si", "name": "Sinhala"},
    {"code": "hr", "name": "Croatian"},
    {"code": "bg", "name": "Bulgarian"},
    {"code": "sk", "name": "Slovak"},
    {"code": "sl", "name": "Slovenian"},
    {"code": "sq", "name": "Albanian"},
]

# (language_code, script_code, is_default, is_pronunciation, learning_order)
LANGUAGE_SCRIPT_ROWS = [
    ("wu", "latin_translit", False, False, 1),
    ("wu", "han_simplified", True, True, 2),
    ("pa", "latin_translit", False, False, 1),
    ("pa", "gurmukhi", True, True, 2),
    ("my", "latin_translit", False, False, 1),
    ("my", "myanmar", True, True, 2),
    ("km", "latin_translit", False, False, 1),
    ("km", "khmer", True, True, 2),
    ("ne", "latin_translit", False, False, 1),
    ("ne", "devanagari", True, True, 2),
    ("af", "latin", True, True, 1),
    ("si", "latin_translit", False, False, 1),
    ("si", "sinhala", True, True, 2),
    ("hr", "latin", True, True, 1),
    ("bg", "latin_translit", False, False, 1),
    ("bg", "cyrillic", True, True, 2),
    ("sk", "latin", True, True, 1),
    ("sl", "latin", True, True, 1),
    ("sq", "latin", True, True, 1),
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
