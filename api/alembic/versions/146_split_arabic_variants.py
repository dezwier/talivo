"""Split Arabic into MSA and major dialect variants.

Revision ID: 146_arabic_variants
Revises: 145_caucasus_central_asia
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "146_arabic_variants"
down_revision = "145_caucasus_central_asia"
branch_labels = None
depends_on = None

NEW_LANGUAGES = [
    {
        "code": "eg",
        "name": "Arabic (Egyptian)",
        "has_gender": True,
        "has_multiple_articles": True,
    },
    {
        "code": "pd",
        "name": "Arabic (Palestinian)",
        "has_gender": True,
        "has_multiple_articles": True,
    },
    {
        "code": "sh",
        "name": "Arabic (Levantine)",
        "has_gender": True,
        "has_multiple_articles": True,
    },
    {
        "code": "ma",
        "name": "Arabic (Maghrebi)",
        "has_gender": True,
        "has_multiple_articles": True,
    },
    {
        "code": "ae",
        "name": "Arabic (Gulf)",
        "has_gender": True,
        "has_multiple_articles": True,
    },
]

ARABIC_SCRIPT_ROWS = [
    ("latin_translit", False, False, 1),
    ("arabic", True, True, 2),
]


def upgrade() -> None:
    op.execute(
        sa.text("UPDATE languages SET name = 'Arabic (MSA)' WHERE code = 'ar'")
    )

    languages_table = sa.table(
        "languages",
        sa.column("code", sa.String),
        sa.column("name", sa.String),
        sa.column("has_gender", sa.Boolean),
        sa.column("has_multiple_articles", sa.Boolean),
    )
    op.bulk_insert(languages_table, NEW_LANGUAGES)

    for language_code in (lang["code"] for lang in NEW_LANGUAGES):
        for script_code, is_default, is_pronunciation, learning_order in ARABIC_SCRIPT_ROWS:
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
        sa.text("UPDATE languages SET name = 'Arabic' WHERE code = 'ar'")
    )
