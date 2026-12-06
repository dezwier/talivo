"""Add Pali, Old English, Literary Chinese, Biblical Hebrew, Old Church Slavonic.

Revision ID: 159_ancient_languages
Revises: 158_fun_languages
Create Date: 2026-08-16
"""

import json

import sqlalchemy as sa

from alembic import op

revision = "159_ancient_languages"
down_revision = "158_fun_languages"
branch_labels = None
depends_on = None

NEW_LANGUAGES = [
    {
        "code": "pi",
        "name": "Pali",
        "has_gender": True,
        "has_multiple_articles": False,
        "category": "ancient",
    },
    {
        "code": "oe",
        "name": "Old English",
        "has_gender": True,
        "has_multiple_articles": True,
        "category": "ancient",
    },
    {
        "code": "wy",
        "name": "Literary Chinese",
        "has_gender": False,
        "has_multiple_articles": False,
        "category": "ancient",
    },
    {
        "code": "bh",
        "name": "Biblical Hebrew",
        "has_gender": True,
        "has_multiple_articles": False,
        "category": "ancient",
    },
    {
        "code": "cu",
        "name": "Old Church Slavonic",
        "has_gender": True,
        "has_multiple_articles": False,
        "category": "ancient",
    },
]

LANGUAGE_SCRIPT_ROWS = [
    ("pi", "latin_translit", False, False, 1),
    ("pi", "devanagari", True, True, 2),
    ("oe", "latin", True, True, 1),
    ("wy", "latin_translit", False, False, 1),
    ("wy", "han_traditional", True, True, 2),
    ("bh", "latin_translit", False, False, 1),
    ("bh", "hebrew", True, True, 2),
    ("cu", "latin_translit", False, False, 1),
    ("cu", "cyrillic", True, True, 2),
]

NEW_LANGUAGE_CODES = tuple(lang["code"] for lang in NEW_LANGUAGES)


def _merge_enabled_language_codes(codes: tuple[str, ...], *, add: bool) -> None:
    bind = op.get_bind()
    row = bind.execute(
        sa.text("SELECT value_json FROM app_setting WHERE key = 'enabled_language_codes'")
    ).fetchone()
    if row is None or not row[0]:
        return
    current = json.loads(row[0])
    if not isinstance(current, list):
        return
    merged = {str(code).strip().lower() for code in current if code}
    if add:
        merged.update(codes)
    else:
        merged.difference_update(codes)
    bind.execute(
        sa.text(
            "UPDATE app_setting SET value_json = :payload WHERE key = 'enabled_language_codes'"
        ).bindparams(payload=json.dumps(sorted(merged), separators=(",", ":")))
    )


def upgrade() -> None:
    languages_table = sa.table(
        "languages",
        sa.column("code", sa.String),
        sa.column("name", sa.String),
        sa.column("has_gender", sa.Boolean),
        sa.column("has_multiple_articles", sa.Boolean),
        sa.column("category", sa.String),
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

    _merge_enabled_language_codes(NEW_LANGUAGE_CODES, add=True)


def downgrade() -> None:
    _merge_enabled_language_codes(NEW_LANGUAGE_CODES, add=False)
    codes_csv = ", ".join(f"'{code}'" for code in NEW_LANGUAGE_CODES)
    op.execute(f"DELETE FROM language_script WHERE language_code IN ({codes_csv})")
    op.execute(f"DELETE FROM languages WHERE code IN ({codes_csv})")
