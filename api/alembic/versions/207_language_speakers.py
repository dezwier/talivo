"""languages.speakers: a rough count of the people who speak a language, first or second language.

Rounded figures in the spirit of Ethnologue's totals; they only rank languages (the admin's Cards
tab shows them, and the prefills make a language with more speakers first when users tie). A
variety counts the speakers of the places it is the standard: British English the English
speakers outside the Americas, Spain's Spanish Spain's, Portugal's Portuguese Portugal's and
Africa's, Flemish Belgium's Dutch. Ancient and invented languages count 0.

Revision ID: 207_language_speakers
Revises: 206_language_grammar_flags
"""

import sqlalchemy as sa

from alembic import op

revision = "207_language_speakers"
down_revision = "206_language_grammar_flags"
branch_labels = None
depends_on = None

# Millions of speakers by language code.
MILLIONS: dict[str, float] = {
    # English, Spanish, Portuguese, Dutch, Arabic and Chinese by variety
    "en": 1100, "us": 400,
    "es": 60, "xl": 500,
    "pt": 55, "br": 215,
    "nl": 6.5, "nd": 18,
    "ar": 330, "eg": 110, "sh": 55, "pd": 6, "ma": 80, "ae": 35,
    "zh": 1140, "hk": 85, "wu": 82,
    # Europe
    "fr": 310, "de": 135, "it": 68, "ru": 255, "pl": 41, "uk": 39, "ro": 26, "el": 13.5,
    "cs": 11, "sk": 7, "hu": 13, "sv": 13, "da": 6, "no": 5.3, "fi": 5.8, "is": 0.4,
    "lt": 3, "lv": 2, "ee": 1.2, "hr": 5.6, "bs": 2.5, "sr": 10, "sl": 2.5, "bg": 8,
    "mk": 2, "sq": 7.5, "be": 5, "ca": 10, "eu": 0.95, "ga": 1.9, "gd": 0.06, "cy": 0.9,
    "mt": 0.5, "eo": 0.1, "ia": 0.001,
    # Asia
    "jp": 125, "ko": 82, "hi": 610, "bn": 285, "ur": 230, "pa": 150, "mr": 99, "te": 96,
    "ta": 87, "gu": 62, "kn": 59, "ml": 37, "or": 39, "ne": 32, "si": 17, "sd": 33,
    "fa": 80, "ps": 50, "ku": 30, "tr": 90, "az": 33, "uz": 35, "kk": 16, "ky": 5,
    "tk": 7, "tg": 9, "mn": 6, "bo": 6, "hy": 5.4, "ka": 4, "he": 9.5,
    "th": 61, "vi": 86, "my": 43, "km": 18, "lo": 30, "id": 250, "ms": 60, "jv": 68,
    "tl": 83,
    # Africa and the Pacific
    "sw": 87, "am": 60, "ti": 9.5, "om": 45, "so": 24, "ha": 94, "yo": 46, "ig": 31,
    "zu": 28, "xh": 19, "af": 18, "mg": 25, "mi": 0.19,
    # Ancient and invented
    "la": 0, "sa": 0, "pi": 0, "ag": 0, "oe": 0, "on": 0, "cu": 0, "bh": 0, "wy": 0,
    "ev": 0, "hv": 0, "dt": 0,
}


def upgrade() -> None:
    op.add_column("languages", sa.Column("speakers", sa.BigInteger(), nullable=True))
    for code, millions in MILLIONS.items():
        op.execute(f"UPDATE languages SET speakers = {round(millions * 1_000_000)} WHERE code = '{code}'")


def downgrade() -> None:
    op.drop_column("languages", "speakers")
