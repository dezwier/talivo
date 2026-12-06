"""Serbian: use native latin only, drop latin_translit.

Revision ID: 142_sr_latin_only
Revises: 141_lang_script_variants
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "142_sr_latin_only"
down_revision = "141_lang_script_variants"
branch_labels = None
depends_on = None


def _upsert(language_code: str, script_code: str, is_default: bool, is_pronunciation: bool, learning_order: int) -> None:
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
    op.execute(
        sa.text(
            """
            DELETE FROM language_script AS ls
            USING script AS s
            WHERE ls.language_code = 'sr'
              AND ls.script_id = s.id
              AND s.code = 'latin_translit'
            """
        )
    )
    _upsert("sr", "latin", False, False, 1)
    _upsert("sr", "cyrillic", True, True, 2)


def downgrade() -> None:
    _upsert("sr", "latin_translit", False, False, 1)
    _upsert("sr", "latin", False, False, 2)
    _upsert("sr", "cyrillic", True, True, 3)
