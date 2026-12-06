"""Add script.learning_font_size for learning-language UI scaling.

Revision ID: 125_script_learning_font_size
Revises: 124_lang_script_default
Create Date: 2026-05-03
"""

import sqlalchemy as sa

from alembic import op

revision = "125_script_learning_font_size"
down_revision = "124_lang_script_default"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "script",
        sa.Column(
            "learning_font_size",
            sa.Float(),
            nullable=False,
            server_default="1.0",
        ),
    )
    connection = op.get_bind()
    # Relative scale vs widget base font (same idea as former client multipliers).
    # JP-oriented tuning: latin transliteration slightly larger; Kanji slightly
    # smaller than the old 1.5 so learners who read Kanji well get denser lines.
    for code, value in (
        ("kanji", 1.38),
        ("latin_translit", 1.08),
        ("hiragana", 1.12),
        ("katakana", 1.28),
        ("han_simplified", 1.28),
        ("han_traditional", 1.28),
        ("arabic", 1.35),
        ("thai", 1.22),
    ):
        connection.execute(
            sa.text(
                "UPDATE script SET learning_font_size = :val WHERE code = :code"
            ),
            {"val": value, "code": code},
        )


def downgrade() -> None:
    op.drop_column("script", "learning_font_size")
