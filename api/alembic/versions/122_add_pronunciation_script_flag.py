"""Add pronunciation-script flag for language-script rows.

Revision ID: 122_pronunciation_script_flag
Revises: 121_lang_capability_flags
Create Date: 2026-04-16
"""

# pylint: disable=no-member

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = "122_pronunciation_script_flag"
down_revision = "121_lang_capability_flags"
branch_labels = None
depends_on = None


def _validate_pronunciation_selection() -> None:
    connection = op.get_bind()
    rows = connection.execute(
        sa.text(
            """
            SELECT language_code, COUNT(*) AS pronunciation_count
            FROM language_script
            WHERE is_pronunciation = TRUE
            GROUP BY language_code
            """
        )
    ).fetchall()
    count_by_language = {str(row[0]): int(row[1]) for row in rows}
    all_languages = {
        str(row[0])
        for row in connection.execute(
            sa.text("SELECT DISTINCT language_code FROM language_script")
        ).fetchall()
    }

    invalid_languages = sorted(
        language_code
        for language_code in all_languages
        if count_by_language.get(language_code, 0) != 1
    )
    if invalid_languages:
        raise RuntimeError(
            "Every language must have exactly one pronunciation script. "
            f"Invalid languages: {invalid_languages}"
        )


def upgrade() -> None:
    op.add_column(
        "language_script",
        sa.Column(
            "is_pronunciation",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
    )

    # Default behavior for existing languages: use current default script.
    op.execute(
        """
        UPDATE language_script
        SET is_pronunciation = TRUE
        WHERE is_default = TRUE
        """
    )

    # Japanese pronunciation should use hiragana when available.
    op.execute(
        """
        UPDATE language_script
        SET is_pronunciation = FALSE
        WHERE language_code = 'jp'
        """
    )
    op.execute(
        """
        UPDATE language_script AS ls
        SET is_pronunciation = TRUE
        FROM script AS s
        WHERE ls.script_id = s.id
          AND ls.language_code = 'jp'
          AND s.code = 'hiragana'
        """
    )

    _validate_pronunciation_selection()

    op.create_index(
        "uq_language_script_pronunciation_per_language",
        "language_script",
        ["language_code"],
        unique=True,
        postgresql_where=sa.text("is_pronunciation = true"),
    )
    op.alter_column("language_script", "is_pronunciation", server_default=None)


def downgrade() -> None:
    op.drop_index(
        "uq_language_script_pronunciation_per_language",
        table_name="language_script",
    )
    op.drop_column("language_script", "is_pronunciation")
