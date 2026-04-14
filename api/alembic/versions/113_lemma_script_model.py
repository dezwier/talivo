"""Add script-aware lemma tables and backfill.

Revision ID: 113_lemma_script_model
Revises: 112_user_grammar_read_event
Create Date: 2026-04-13
"""

from alembic import op
import sqlalchemy as sa


revision = "113_lemma_script_model"
down_revision = "112_user_grammar_read_event"
branch_labels = None
depends_on = None


SCRIPT_ROWS = [
    # Latin & transliteration
    {"id": 1, "code": "latin", "name": "Latin", "type": "alphabet"},
    {"id": 2, "code": "latin_translit", "name": "Latin (Transliteration)", "type": "alphabet"},
    # East Asia
    {"id": 10, "code": "hiragana", "name": "Hiragana", "type": "syllabary"},
    {"id": 11, "code": "katakana", "name": "Katakana", "type": "syllabary"},
    {"id": 12, "code": "kanji", "name": "Kanji", "type": "logographic"},
    {"id": 13, "code": "han_simplified", "name": "Chinese Simplified", "type": "logographic"},
    {"id": 14, "code": "han_traditional", "name": "Chinese Traditional", "type": "logographic"},
    {"id": 15, "code": "hangul", "name": "Hangul", "type": "alphabet"},
    # European / Eurasian
    {"id": 20, "code": "cyrillic", "name": "Cyrillic", "type": "alphabet"},
    {"id": 21, "code": "greek", "name": "Greek", "type": "alphabet"},
    {"id": 22, "code": "armenian", "name": "Armenian", "type": "alphabet"},
    {"id": 23, "code": "georgian", "name": "Georgian", "type": "alphabet"},
    # Middle East
    {"id": 30, "code": "arabic", "name": "Arabic", "type": "abjad"},
    {"id": 31, "code": "hebrew", "name": "Hebrew", "type": "abjad"},
    {"id": 32, "code": "syriac", "name": "Syriac", "type": "abjad"},
    # South Asia
    {"id": 40, "code": "devanagari", "name": "Devanagari", "type": "abugida"},
    {"id": 41, "code": "bengali", "name": "Bengali", "type": "abugida"},
    {"id": 42, "code": "gurmukhi", "name": "Gurmukhi", "type": "abugida"},
    {"id": 43, "code": "gujarati", "name": "Gujarati", "type": "abugida"},
    {"id": 44, "code": "oriya", "name": "Oriya", "type": "abugida"},
    {"id": 45, "code": "tamil", "name": "Tamil", "type": "abugida"},
    {"id": 46, "code": "telugu", "name": "Telugu", "type": "abugida"},
    {"id": 47, "code": "kannada", "name": "Kannada", "type": "abugida"},
    {"id": 48, "code": "malayalam", "name": "Malayalam", "type": "abugida"},
    {"id": 49, "code": "sinhala", "name": "Sinhala", "type": "abugida"},
    # Southeast Asia
    {"id": 60, "code": "thai", "name": "Thai", "type": "abugida"},
    {"id": 61, "code": "lao", "name": "Lao", "type": "abugida"},
    {"id": 62, "code": "khmer", "name": "Khmer", "type": "abugida"},
    {"id": 63, "code": "myanmar", "name": "Myanmar", "type": "abugida"},
    # East / Central Asia
    {"id": 70, "code": "mongolian_traditional", "name": "Mongolian (Traditional)", "type": "alphabet"},
    # Africa
    {"id": 80, "code": "geez", "name": "Geʽez (Ethiopic)", "type": "abugida"},
    # Indigenous / special cases
    {"id": 90, "code": "tifinagh", "name": "Tifinagh", "type": "abjad"},
    {"id": 91, "code": "canadian_aboriginal", "name": "Canadian Aboriginal Syllabics", "type": "syllabary"},
    # Other notable
    {"id": 100, "code": "thaana", "name": "Thaana", "type": "abjad"},
    {"id": 101, "code": "nko", "name": "N’Ko", "type": "alphabet"},
    {"id": 102, "code": "vai", "name": "Vai", "type": "syllabary"},
]


LANGUAGE_SCRIPT_CODES = {
    "en": ["latin"],
    "es": ["latin"],
    "it": ["latin"],
    "fr": ["latin"],
    "de": ["latin"],
    "nl": ["latin"],
    "lt": ["latin"],
    "lv": ["latin"],
    "pt": ["latin"],
    "is": ["latin"],
    "da": ["latin"],
    "fi": ["latin"],
    "no": ["latin"],
    "sv": ["latin"],
    "ro": ["latin"],
    "pl": ["latin"],
    "tr": ["latin"],
    "ev": ["latin"],
    "jp": ["kanji", "hiragana", "katakana", "latin_translit"],
    "zh": ["han_simplified", "han_traditional", "latin_translit"],
    "ar": ["arabic", "latin_translit"],
    "el": ["greek", "latin_translit"],
    "uk": ["cyrillic", "latin_translit"],
    "hi": ["devanagari", "latin_translit"],
    "th": ["thai", "latin_translit"],
    "ee": ["latin"],
}


def _assert_all_languages_and_scripts_exist() -> None:
    connection = op.get_bind()

    language_codes = sorted(LANGUAGE_SCRIPT_CODES.keys())
    script_codes = sorted({script_code for codes in LANGUAGE_SCRIPT_CODES.values() for script_code in codes})

    existing_languages = {
        row[0]
        for row in connection.execute(
            sa.text("SELECT code FROM languages WHERE code = ANY(:codes)"),
            {"codes": language_codes},
        )
    }
    missing_languages = set(language_codes) - existing_languages
    if missing_languages:
        raise RuntimeError(f"Missing language rows required for language_script seed: {sorted(missing_languages)}")

    existing_scripts = {
        row[0]
        for row in connection.execute(
            sa.text("SELECT code FROM script WHERE code = ANY(:codes)"),
            {"codes": script_codes},
        )
    }
    missing_scripts = set(script_codes) - existing_scripts
    if missing_scripts:
        raise RuntimeError(f"Missing script rows required for language_script seed: {sorted(missing_scripts)}")


def _seed_language_script() -> None:
    connection = op.get_bind()
    script_code_to_id = {
        row[0]: row[1]
        for row in connection.execute(
            sa.text("SELECT code, id FROM script"),
        )
    }

    language_script_table = sa.table(
        "language_script",
        sa.column("language_code", sa.String),
        sa.column("script_id", sa.Integer),
        sa.column("is_default", sa.Boolean),
        sa.column("learning_order", sa.Integer),
    )

    rows = []
    for language_code, script_codes in LANGUAGE_SCRIPT_CODES.items():
        for idx, script_code in enumerate(script_codes, start=1):
            rows.append(
                {
                    "language_code": language_code,
                    "script_id": script_code_to_id[script_code],
                    "is_default": idx == 1,
                    "learning_order": idx,
                }
            )

    op.bulk_insert(language_script_table, rows)


def upgrade() -> None:
    op.create_table(
        "script",
        sa.Column("id", sa.Integer(), autoincrement=False, nullable=False),
        sa.Column("code", sa.String(), nullable=False),
        sa.Column("name", sa.String(), nullable=False),
        sa.Column("type", sa.String(), nullable=False),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(op.f("ix_script_code"), "script", ["code"], unique=True)

    op.create_table(
        "language_script",
        sa.Column("language_code", sa.String(length=2), nullable=False),
        sa.Column("script_id", sa.Integer(), nullable=False),
        sa.Column("is_default", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("learning_order", sa.Integer(), nullable=False, server_default="1"),
        sa.ForeignKeyConstraint(["language_code"], ["languages.code"]),
        sa.ForeignKeyConstraint(["script_id"], ["script.id"]),
        sa.PrimaryKeyConstraint("language_code", "script_id"),
    )
    op.create_index(op.f("ix_language_script_language_code"), "language_script", ["language_code"], unique=False)
    op.create_index(op.f("ix_language_script_script_id"), "language_script", ["script_id"], unique=False)
    op.create_index(
        "uq_language_script_default_per_language",
        "language_script",
        ["language_code"],
        unique=True,
        postgresql_where=sa.text("is_default = true"),
    )

    op.create_table(
        "lemma_script",
        sa.Column("lemma_id", sa.Integer(), nullable=False),
        sa.Column("script_id", sa.Integer(), nullable=False),
        sa.Column("text", sa.String(), nullable=False),
        sa.ForeignKeyConstraint(["lemma_id"], ["lemma.id"]),
        sa.ForeignKeyConstraint(["script_id"], ["script.id"]),
        sa.PrimaryKeyConstraint("lemma_id", "script_id"),
    )
    op.create_index(op.f("ix_lemma_script_lemma_id"), "lemma_script", ["lemma_id"], unique=False)
    op.create_index(op.f("ix_lemma_script_script_id"), "lemma_script", ["script_id"], unique=False)

    script_table = sa.table(
        "script",
        sa.column("id", sa.Integer),
        sa.column("code", sa.String),
        sa.column("name", sa.String),
        sa.column("type", sa.String),
    )
    op.bulk_insert(script_table, SCRIPT_ROWS)

    _assert_all_languages_and_scripts_exist()
    _seed_language_script()

    op.execute(
        """
        INSERT INTO lemma_script (lemma_id, script_id, text)
        SELECT lemma.id, language_script.script_id, lemma.term
        FROM lemma
        JOIN language_script
          ON language_script.language_code = lemma.language_code
         AND language_script.is_default = TRUE
        WHERE lemma.term IS NOT NULL
          AND BTRIM(lemma.term) <> ''
        ON CONFLICT (lemma_id, script_id) DO NOTHING
        """
    )

    op.alter_column("language_script", "is_default", server_default=None)
    op.alter_column("language_script", "learning_order", server_default=None)


def downgrade() -> None:
    op.drop_index(op.f("ix_lemma_script_script_id"), table_name="lemma_script")
    op.drop_index(op.f("ix_lemma_script_lemma_id"), table_name="lemma_script")
    op.drop_table("lemma_script")

    op.drop_index("uq_language_script_default_per_language", table_name="language_script")
    op.drop_index(op.f("ix_language_script_script_id"), table_name="language_script")
    op.drop_index(op.f("ix_language_script_language_code"), table_name="language_script")
    op.drop_table("language_script")

    op.drop_index(op.f("ix_script_code"), table_name="script")
    op.drop_table("script")
