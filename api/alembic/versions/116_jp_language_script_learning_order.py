"""Set Japanese language_script learning order to Latin-first.

Revision ID: 116_jp_script_order
Revises: 115_backfill_exercise_uls
Create Date: 2026-04-15
"""

import sqlalchemy as sa

from alembic import op

revision = "116_jp_script_order"
down_revision = "115_backfill_exercise_uls"
branch_labels = None
depends_on = None


def upgrade() -> None:
    connection = op.get_bind()
    connection.execute(
        sa.text(
            """
        UPDATE language_script AS ls
        SET learning_order = CASE s.code
            WHEN 'latin_translit' THEN 1
            WHEN 'hiragana' THEN 2
            WHEN 'katakana' THEN 3
            WHEN 'kanji' THEN 4
            ELSE ls.learning_order
        END
        FROM script AS s
        WHERE ls.script_id = s.id
          AND ls.language_code = 'jp'
          AND s.code IN ('latin_translit', 'hiragana', 'katakana', 'kanji')
        """
        )
    )


def downgrade() -> None:
    connection = op.get_bind()
    connection.execute(
        sa.text(
            """
        UPDATE language_script AS ls
        SET learning_order = CASE s.code
            WHEN 'kanji' THEN 1
            WHEN 'hiragana' THEN 2
            WHEN 'katakana' THEN 3
            WHEN 'latin_translit' THEN 4
            ELSE ls.learning_order
        END
        FROM script AS s
        WHERE ls.script_id = s.id
          AND ls.language_code = 'jp'
          AND s.code IN ('latin_translit', 'hiragana', 'katakana', 'kanji')
        """
        )
    )
