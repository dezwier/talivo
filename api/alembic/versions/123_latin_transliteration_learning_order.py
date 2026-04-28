"""Set latin transliteration first for multi-script languages.

Revision ID: 123_latin_translit_order
Revises: 122_pronunciation_script_flag
Create Date: 2026-04-28
"""

from alembic import op
import sqlalchemy as sa


revision = "123_latin_translit_order"
down_revision = "122_pronunciation_script_flag"
branch_labels = None
depends_on = None


def upgrade() -> None:
    connection = op.get_bind()
    connection.execute(
        sa.text(
            """
            WITH desired(language_code, script_code, learning_order) AS (
                VALUES
                    ('jp', 'latin_translit', 1),
                    ('jp', 'hiragana', 2),
                    ('jp', 'katakana', 3),
                    ('jp', 'kanji', 4),
                    ('zh', 'latin_translit', 1),
                    ('zh', 'han_simplified', 2),
                    ('zh', 'han_traditional', 3),
                    ('ar', 'latin_translit', 1),
                    ('ar', 'arabic', 2),
                    ('el', 'latin_translit', 1),
                    ('el', 'greek', 2),
                    ('uk', 'latin_translit', 1),
                    ('uk', 'cyrillic', 2),
                    ('hi', 'latin_translit', 1),
                    ('hi', 'devanagari', 2),
                    ('th', 'latin_translit', 1),
                    ('th', 'thai', 2)
            )
            UPDATE language_script AS ls
            SET learning_order = desired.learning_order,
                is_default = (desired.learning_order = 1)
            FROM desired
            JOIN script AS s ON s.code = desired.script_code
            WHERE ls.language_code = desired.language_code
              AND ls.script_id = s.id
            """
        )
    )


def downgrade() -> None:
    connection = op.get_bind()
    connection.execute(
        sa.text(
            """
            WITH desired(language_code, script_code, learning_order) AS (
                VALUES
                    ('jp', 'latin_translit', 1),
                    ('jp', 'hiragana', 2),
                    ('jp', 'katakana', 3),
                    ('jp', 'kanji', 4),
                    ('zh', 'han_simplified', 1),
                    ('zh', 'han_traditional', 2),
                    ('zh', 'latin_translit', 3),
                    ('ar', 'arabic', 1),
                    ('ar', 'latin_translit', 2),
                    ('el', 'greek', 1),
                    ('el', 'latin_translit', 2),
                    ('uk', 'cyrillic', 1),
                    ('uk', 'latin_translit', 2),
                    ('hi', 'devanagari', 1),
                    ('hi', 'latin_translit', 2),
                    ('th', 'thai', 1),
                    ('th', 'latin_translit', 2)
            )
            UPDATE language_script AS ls
            SET learning_order = desired.learning_order,
                is_default = (desired.learning_order = 1)
            FROM desired
            JOIN script AS s ON s.code = desired.script_code
            WHERE ls.language_code = desired.language_code
              AND ls.script_id = s.id
            """
        )
    )
