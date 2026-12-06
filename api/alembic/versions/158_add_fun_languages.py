"""Add language category and Sanskrit, Ancient Greek, Old Norse, Maori, Dothraki, High Valyrian.

Revision ID: 158_fun_languages
Revises: 157_drop_admin_cron_run
Create Date: 2026-08-16
"""

import sqlalchemy as sa

from alembic import op

revision = "158_fun_languages"
down_revision = "157_drop_admin_cron_run"
branch_labels = None
depends_on = None

NEW_LANGUAGES = [
    {
        "code": "sa",
        "name": "Sanskrit",
        "has_gender": True,
        "has_multiple_articles": False,
        "category": "ancient",
    },
    {
        "code": "ag",
        "name": "Ancient Greek",
        "has_gender": True,
        "has_multiple_articles": True,
        "category": "ancient",
    },
    {
        "code": "on",
        "name": "Old Norse",
        "has_gender": True,
        "has_multiple_articles": True,
        "category": "ancient",
    },
    {
        "code": "mi",
        "name": "Maori",
        "has_gender": False,
        "has_multiple_articles": False,
        "category": "living",
    },
    {
        "code": "dt",
        "name": "Dothraki",
        "has_gender": False,
        "has_multiple_articles": False,
        "category": "fictional",
    },
    {
        "code": "hv",
        "name": "High Valyrian",
        "has_gender": False,
        "has_multiple_articles": False,
        "category": "fictional",
    },
]

LANGUAGE_SCRIPT_ROWS = [
    ("sa", "latin_translit", False, False, 1),
    ("sa", "devanagari", True, True, 2),
    ("ag", "latin_translit", False, False, 1),
    ("ag", "greek", True, True, 2),
    ("on", "latin", True, True, 1),
    ("mi", "latin", True, True, 1),
    ("dt", "latin", True, True, 1),
    ("hv", "latin", True, True, 1),
]

NEW_LANGUAGE_CODES = tuple(lang["code"] for lang in NEW_LANGUAGES)


def upgrade() -> None:
    op.add_column(
        "languages",
        sa.Column(
            "category",
            sa.String(length=16),
            nullable=False,
            server_default="living",
        ),
    )
    op.create_check_constraint(
        "ck_languages_category",
        "languages",
        "category IN ('living', 'ancient', 'fictional')",
    )
    op.execute(
        sa.text("UPDATE languages SET category = 'ancient' WHERE code = 'la'")
    )
    op.execute(
        sa.text("UPDATE languages SET category = 'fictional' WHERE code = 'ev'")
    )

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


def downgrade() -> None:
    codes_csv = ", ".join(f"'{code}'" for code in NEW_LANGUAGE_CODES)
    op.execute(f"DELETE FROM language_script WHERE language_code IN ({codes_csv})")
    op.execute(f"DELETE FROM languages WHERE code IN ({codes_csv})")
    op.drop_constraint("ck_languages_category", "languages", type_="check")
    op.drop_column("languages", "category")
