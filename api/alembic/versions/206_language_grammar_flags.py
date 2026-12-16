"""Correct languages.has_gender and languages.has_multiple_articles where they were wrong.

has_gender: these languages have grammatical gender and get it: Croatian, Czech, Slovak, Slovenian,
Bulgarian, Albanian, Urdu, Marathi, Gujarati, Punjabi, Welsh, Irish, Scottish Gaelic, Dutch
(Netherlands, like Flemish), Catalan, Amharic, Tigrinya, Somali, Oromo, Hausa. Armenian has none.

has_multiple_articles: Dutch (Netherlands, de/het) and Catalan (el/la/l'/els/les) get it. Serbian
and Bosnian have no articles, and the Arabic dialects one that never changes (al-/el-, as MSA).

The flags pick what new lemmas ask the LLM for and what the cards show; words already generated
keep what they hold (none have a gender yet in the languages that get it).

Revision ID: 206_language_grammar_flags
Revises: 205_grammar_catalog_llm_model
"""

from alembic import op

revision = "206_language_grammar_flags"
down_revision = "205_grammar_catalog_llm_model"
branch_labels = None
depends_on = None

GENDER_ON = (
    "hr", "cs", "sk", "sl", "bg", "sq", "ur", "mr", "gu", "pa",
    "cy", "ga", "gd", "nd", "ca", "am", "ti", "so", "om", "ha",
)
GENDER_OFF = ("hy",)
ARTICLES_ON = ("nd", "ca")
ARTICLES_OFF = ("bs", "sr", "eg", "sh", "pd", "ma", "ae")


def _set(column: str, value: bool, codes: tuple[str, ...]) -> None:
    listed = ", ".join(f"'{code}'" for code in codes)
    op.execute(f"UPDATE languages SET {column} = {str(value).upper()} WHERE code IN ({listed})")


def upgrade() -> None:
    _set("has_gender", True, GENDER_ON)
    _set("has_gender", False, GENDER_OFF)
    _set("has_multiple_articles", True, ARTICLES_ON)
    _set("has_multiple_articles", False, ARTICLES_OFF)


def downgrade() -> None:
    _set("has_gender", False, GENDER_ON)
    _set("has_gender", True, GENDER_OFF)
    _set("has_multiple_articles", False, ARTICLES_ON)
    _set("has_multiple_articles", True, ARTICLES_OFF)
