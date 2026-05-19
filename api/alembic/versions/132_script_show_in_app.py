"""Add show_in_app flag to script and normalize JP language_script rows.

Revision ID: 132_script_show_in_app
Revises: 131_topic_word_type
Create Date: 2026-05-19
"""

# pylint: disable=no-member

from alembic import op
import sqlalchemy as sa


revision = "132_script_show_in_app"
down_revision = "131_topic_word_type"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "script",
        sa.Column(
            "show_in_app",
            sa.Boolean(),
            nullable=False,
            server_default=sa.true(),
        ),
    )
    op.execute(
        """
        UPDATE script
        SET show_in_app = FALSE
        WHERE code = 'hiragana'
        """
    )
    op.alter_column("script", "show_in_app", server_default=None)

    # Remove katakana from Japanese language_script links.
    op.execute(
        """
        DELETE FROM language_script AS ls
        USING script AS s
        WHERE ls.language_code = 'jp'
          AND ls.script_id = s.id
          AND s.code = 'katakana'
        """
    )

    # Clear pronunciation flags first — unique index allows one per language.
    op.execute(
        """
        UPDATE language_script
        SET is_pronunciation = FALSE
        WHERE language_code = 'jp'
        """
    )

    # Ensure hiragana is linked for Japanese (upsert learning_order / flags).
    op.execute(
        """
        INSERT INTO language_script (language_code, script_id, is_default, is_pronunciation, learning_order)
        SELECT 'jp', s.id, FALSE, TRUE, 3
        FROM script AS s
        WHERE s.code = 'hiragana'
        ON CONFLICT (language_code, script_id) DO UPDATE
        SET is_default = EXCLUDED.is_default,
            is_pronunciation = EXCLUDED.is_pronunciation,
            learning_order = EXCLUDED.learning_order
        """
    )

    # Normalize visible JP scripts: latin_translit (1), kanji (2, default).
    op.execute(
        """
        UPDATE language_script AS ls
        SET learning_order = 1,
            is_default = FALSE,
            is_pronunciation = FALSE
        FROM script AS s
        WHERE ls.language_code = 'jp'
          AND ls.script_id = s.id
          AND s.code = 'latin_translit'
        """
    )
    op.execute(
        """
        UPDATE language_script AS ls
        SET learning_order = 2,
            is_default = TRUE,
            is_pronunciation = FALSE
        FROM script AS s
        WHERE ls.language_code = 'jp'
          AND ls.script_id = s.id
          AND s.code = 'kanji'
        """
    )

    # Re-assert hiragana as the sole pronunciation script after other updates.
    op.execute(
        """
        UPDATE language_script AS ls
        SET is_pronunciation = TRUE,
            is_default = FALSE,
            learning_order = 3
        FROM script AS s
        WHERE ls.language_code = 'jp'
          AND ls.script_id = s.id
          AND s.code = 'hiragana'
        """
    )


def downgrade() -> None:
    op.execute(
        """
        UPDATE script
        SET show_in_app = TRUE
        WHERE code = 'hiragana'
        """
    )
    op.drop_column("script", "show_in_app")
