"""Add Amharic, Hausa, Yoruba, Igbo, Oromo, Somali, Malagasy, Zulu, Xhosa, Tigrinya.

Revision ID: 137_african_langs
Revises: 136_regional_langs
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "137_african_langs"
down_revision = "136_regional_langs"
branch_labels = None
depends_on = None

NEW_LANGUAGES = [
    {"code": "am", "name": "Amharic"},
    {"code": "ha", "name": "Hausa"},
    {"code": "yo", "name": "Yoruba"},
    {"code": "ig", "name": "Igbo"},
    {"code": "om", "name": "Oromo"},
    {"code": "so", "name": "Somali"},
    {"code": "mg", "name": "Malagasy"},
    {"code": "zu", "name": "Zulu"},
    {"code": "xh", "name": "Xhosa"},
    {"code": "ti", "name": "Tigrinya"},
]

LANGUAGE_SCRIPT_ROWS = [
    ("am", "latin_translit", False, False, 1),
    ("am", "geez", True, True, 2),
    ("ha", "latin", True, True, 1),
    ("yo", "latin", True, True, 1),
    ("ig", "latin", True, True, 1),
    ("om", "latin", True, True, 1),
    ("so", "latin", True, True, 1),
    ("mg", "latin", True, True, 1),
    ("zu", "latin", True, True, 1),
    ("xh", "latin", True, True, 1),
    ("ti", "latin_translit", False, False, 1),
    ("ti", "geez", True, True, 2),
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
