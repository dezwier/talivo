"""Add Tier 1–3 languages: South Asian, Central Asian, European.

Revision ID: 144_tier_languages
Revises: 143_russian_hebrew
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "144_tier_languages"
down_revision = "143_russian_hebrew"
branch_labels = None
depends_on = None

NEW_LANGUAGES = [
    {"code": "kn", "name": "Kannada", "has_gender": True, "has_multiple_articles": False},
    {"code": "ml", "name": "Malayalam", "has_gender": True, "has_multiple_articles": False},
    {"code": "or", "name": "Odia", "has_gender": True, "has_multiple_articles": False},
    {"code": "lo", "name": "Lao", "has_gender": False, "has_multiple_articles": False},
    {"code": "ps", "name": "Pashto", "has_gender": True, "has_multiple_articles": False},
    {"code": "sd", "name": "Sindhi", "has_gender": True, "has_multiple_articles": False},
    {"code": "kk", "name": "Kazakh", "has_gender": False, "has_multiple_articles": False},
    {"code": "uz", "name": "Uzbek", "has_gender": False, "has_multiple_articles": False},
    {"code": "az", "name": "Azerbaijani", "has_gender": False, "has_multiple_articles": False},
    {"code": "ku", "name": "Kurdish", "has_gender": False, "has_multiple_articles": False},
    {"code": "mk", "name": "Macedonian", "has_gender": True, "has_multiple_articles": False},
    {"code": "be", "name": "Belarusian", "has_gender": True, "has_multiple_articles": False},
    {"code": "mt", "name": "Maltese", "has_gender": True, "has_multiple_articles": False},
    {"code": "gd", "name": "Scottish Gaelic", "has_gender": False, "has_multiple_articles": False},
    {"code": "cy", "name": "Welsh", "has_gender": False, "has_multiple_articles": False},
]

LANGUAGE_SCRIPT_ROWS = [
    ("kn", "latin_translit", False, False, 1),
    ("kn", "kannada", True, True, 2),
    ("ml", "latin_translit", False, False, 1),
    ("ml", "malayalam", True, True, 2),
    ("or", "latin_translit", False, False, 1),
    ("or", "oriya", True, True, 2),
    ("lo", "latin_translit", False, False, 1),
    ("lo", "lao", True, True, 2),
    ("ps", "latin_translit", False, False, 1),
    ("ps", "arabic", True, True, 2),
    ("sd", "latin_translit", False, False, 1),
    ("sd", "arabic", True, True, 2),
    ("kk", "latin_translit", False, False, 1),
    ("kk", "cyrillic", True, True, 2),
    ("uz", "latin", True, True, 1),
    ("az", "latin", True, True, 1),
    ("ku", "latin_translit", False, False, 1),
    ("ku", "latin", True, True, 2),
    ("ku", "arabic", False, False, 3),
    ("mk", "latin_translit", False, False, 1),
    ("mk", "cyrillic", True, True, 2),
    ("be", "latin_translit", False, False, 1),
    ("be", "cyrillic", True, True, 2),
    ("mt", "latin", True, True, 1),
    ("gd", "latin", True, True, 1),
    ("cy", "latin", True, True, 1),
]

NEW_LANGUAGE_CODES = tuple(lang["code"] for lang in NEW_LANGUAGES)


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
    codes_csv = ", ".join(f"'{code}'" for code in NEW_LANGUAGE_CODES)
    op.execute(f"DELETE FROM language_script WHERE language_code IN ({codes_csv})")
    op.execute(f"DELETE FROM languages WHERE code IN ({codes_csv})")
