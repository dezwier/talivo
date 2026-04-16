"""Add language capability flags for gender and definite articles.

Revision ID: 121_lang_capability_flags
Revises: 120_fix_basic_objects_word
Create Date: 2026-04-16
"""

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = "121_lang_capability_flags"
down_revision = "120_fix_basic_objects_word"
branch_labels = None
depends_on = None


GENDER_LANGUAGE_CODES = (
    "ar",
    "da",
    "de",
    "el",
    "es",
    "fr",
    "hi",
    "is",
    "it",
    "lt",
    "lv",
    "nl",
    "no",
    "pl",
    "pt",
    "ro",
    "sv",
    "uk",
)

MULTIPLE_ARTICLE_LANGUAGE_CODES = (
    "da",
    "de",
    "el",
    "es",
    "fr",
    "is",
    "it",
    "nl",
    "no",
    "pt",
    "ro",
    "sv",
)


def _quoted_csv(values: tuple[str, ...]) -> str:
    return ", ".join(f"'{value}'" for value in values)


def upgrade() -> None:
    op.add_column(
        "languages",
        sa.Column("has_gender", sa.Boolean(), nullable=False, server_default=sa.false()),
    )
    op.add_column(
        "languages",
        sa.Column(
            "has_multiple_articles",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
    )

    op.execute(
        f"""
        UPDATE languages
        SET has_gender = TRUE
        WHERE code IN ({_quoted_csv(GENDER_LANGUAGE_CODES)})
        """
    )
    op.execute(
        f"""
        UPDATE languages
        SET has_multiple_articles = TRUE
        WHERE code IN ({_quoted_csv(MULTIPLE_ARTICLE_LANGUAGE_CODES)})
        """
    )


def downgrade() -> None:
    op.drop_column("languages", "has_multiple_articles")
    op.drop_column("languages", "has_gender")
