"""Split Portuguese; add Javanese, Mongolian, Serbian, Bosnian, Irish Gaelic.

Revision ID: 140_pt_br_more_langs
Revises: 139_spanish_variants
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "140_pt_br_more_langs"
down_revision = "139_spanish_variants"
branch_labels = None
depends_on = None

NEW_LANGUAGES = [
    {
        "code": "br",
        "name": "Portuguese (Brazil)",
        "has_gender": True,
        "has_multiple_articles": True,
    },
    {"code": "jv", "name": "Javanese", "has_gender": False, "has_multiple_articles": False},
    {"code": "mn", "name": "Mongolian", "has_gender": False, "has_multiple_articles": False},
    {
        "code": "sr",
        "name": "Serbian",
        "has_gender": True,
        "has_multiple_articles": True,
    },
    {
        "code": "bs",
        "name": "Bosnian",
        "has_gender": True,
        "has_multiple_articles": True,
    },
    {"code": "ga", "name": "Irish (Gaelic)", "has_gender": False, "has_multiple_articles": False},
]

LANGUAGE_SCRIPT_ROWS = [
    ("br", "latin", True, True, 1),
    ("jv", "latin", True, True, 1),
    ("mn", "latin_translit", False, False, 1),
    ("mn", "cyrillic", True, True, 2),
    ("sr", "latin_translit", False, False, 1),
    ("sr", "cyrillic", True, True, 2),
    ("bs", "latin", True, True, 1),
    ("ga", "latin", True, True, 1),
]


def upgrade() -> None:
    op.execute(
        sa.text("UPDATE languages SET name = 'Portuguese (Portugal)' WHERE code = 'pt'")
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
    codes = ", ".join(f"'{lang['code']}'" for lang in NEW_LANGUAGES)
    op.execute(f"DELETE FROM language_script WHERE language_code IN ({codes})")
    op.execute(f"DELETE FROM languages WHERE code IN ({codes})")
    op.execute(
        sa.text("UPDATE languages SET name = 'Portuguese' WHERE code = 'pt'")
    )
