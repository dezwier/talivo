"""Add Serbian Latin, Punjabi Shahmukhi, Mongolian traditional scripts.

Revision ID: 141_lang_script_variants
Revises: 140_pt_br_more_langs
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "141_lang_script_variants"
down_revision = "140_pt_br_more_langs"
branch_labels = None
depends_on = None

# (language_code, script_code, is_default, is_pronunciation, learning_order)
NEW_ROWS = [
    ("sr", "latin", False, False, 2),
    ("pa", "arabic", False, False, 3),
    ("mn", "mongolian_traditional", False, False, 3),
]

REORDER_ROWS = [
    ("sr", "latin_translit", False, False, 1),
    ("sr", "cyrillic", True, True, 3),
    ("pa", "latin_translit", False, False, 1),
    ("pa", "gurmukhi", True, True, 2),
    ("mn", "latin_translit", False, False, 1),
    ("mn", "cyrillic", True, True, 2),
]


def _insert_language_script(
    language_code: str,
    script_code: str,
    is_default: bool,
    is_pronunciation: bool,
    learning_order: int,
) -> None:
    op.execute(
        sa.text(
            """
            INSERT INTO language_script (
                language_code, script_id, is_default, is_pronunciation, learning_order
            )
            SELECT :language_code, s.id, :is_default, :is_pronunciation, :learning_order
            FROM script AS s
            WHERE s.code = :script_code
            ON CONFLICT (language_code, script_id) DO UPDATE
            SET is_default = EXCLUDED.is_default,
                is_pronunciation = EXCLUDED.is_pronunciation,
                learning_order = EXCLUDED.learning_order
            """
        ).bindparams(
            language_code=language_code,
            script_code=script_code,
            is_default=is_default,
            is_pronunciation=is_pronunciation,
            learning_order=learning_order,
        )
    )


def upgrade() -> None:
    for row in NEW_ROWS:
        _insert_language_script(*row)
    for row in REORDER_ROWS:
        _insert_language_script(*row)


def downgrade() -> None:
    op.execute(
        sa.text(
            """
            DELETE FROM language_script AS ls
            USING script AS s
            WHERE ls.script_id = s.id
              AND (
                (ls.language_code = 'sr' AND s.code = 'latin')
                OR (ls.language_code = 'pa' AND s.code = 'arabic')
                OR (ls.language_code = 'mn' AND s.code = 'mongolian_traditional')
              )
            """
        )
    )
    for row in [
        ("sr", "latin_translit", False, False, 1),
        ("sr", "cyrillic", True, True, 2),
        ("pa", "latin_translit", False, False, 1),
        ("pa", "gurmukhi", True, True, 2),
        ("mn", "latin_translit", False, False, 1),
        ("mn", "cyrillic", True, True, 2),
    ]:
        _insert_language_script(*row)
