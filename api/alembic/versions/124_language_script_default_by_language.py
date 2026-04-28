"""Set language_script defaults per language.

Revision ID: 124_lang_script_default
Revises: 123_latin_translit_order
Create Date: 2026-04-28
"""

# pylint: disable=no-member

from alembic import op
import sqlalchemy as sa


revision = "124_lang_script_default"
down_revision = "123_latin_translit_order"
branch_labels = None
depends_on = None


def upgrade() -> None:
    connection = op.get_bind()
    connection.execute(sa.text("UPDATE language_script SET is_default = FALSE"))
    connection.execute(
        sa.text(
            """
            WITH desired(language_code, script_code) AS (
                VALUES
                    ('jp', 'kanji'),
                    ('zh', 'han_simplified'),
                    ('ar', 'arabic'),
                    ('el', 'greek'),
                    ('uk', 'cyrillic'),
                    ('hi', 'devanagari'),
                    ('th', 'thai')
            )
            UPDATE language_script AS ls
            SET is_default = TRUE
            FROM desired
            JOIN script AS s ON s.code = desired.script_code
            WHERE ls.language_code = desired.language_code
              AND ls.script_id = s.id
            """
        )
    )
    connection.execute(
        sa.text(
            """
            UPDATE language_script AS ls
            SET is_default = TRUE
            WHERE ls.language_code NOT IN ('jp', 'zh', 'ar', 'el', 'uk', 'hi', 'th')
              AND ls.learning_order = 1
            """
        )
    )


def downgrade() -> None:
    connection = op.get_bind()
    connection.execute(sa.text("UPDATE language_script SET is_default = FALSE"))
    connection.execute(
        sa.text(
            """
            UPDATE language_script AS ls
            SET is_default = TRUE
            WHERE ls.learning_order = 1
            """
        )
    )
