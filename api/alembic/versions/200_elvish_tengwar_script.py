"""Elvish gets a second script: Tengwar, next to Latin.

Until now the app drew every Elvish word in Tengwar on its own, wherever it met the
language. Now Tengwar is a script like any other (as kanji next to romaji): a ``tengwar``
row in ``script``, linked to ``ev`` after Latin, and a ``lemma_script`` row for every
Elvish lemma. Latin stays the default and the pronunciation script, so search, audio,
typing and the prompts read what they always did.

A Tengwar row holds the same Latin text as the lemma's Latin row: the letters are drawn
from it where it is shown (``app/utils/tengwar_transcribe.py``, and the same table in the
app), since the font's own codes are plain keyboard characters that capitalising or
searching would break. ``lemma_service.script.upsert_lemma_scripts`` keeps the two rows
alike from here on.

Downgrade takes the script out again, with the progress and the exercises made on it.

Revision ID: 200_elvish_tengwar_script
Revises: 199_everyone_follows_a1_1
"""

import sqlalchemy as sa

from alembic import op

revision = "200_elvish_tengwar_script"
down_revision = "199_everyone_follows_a1_1"
branch_labels = None
depends_on = None

LANGUAGE = "ev"
SCRIPT = "tengwar"


def add_tengwar(bind) -> None:
    if bind.execute(sa.text("SELECT 1 FROM languages WHERE code = :l"), {"l": LANGUAGE}).first() is None:
        return  # no Elvish here (a fresh database)
    script_id = bind.execute(sa.text("SELECT id FROM script WHERE code = :c"), {"c": SCRIPT}).scalar()
    if script_id is None:
        # The id is given here: the deployed table's id column has no default to fill it in.
        script_id = bind.execute(sa.text("SELECT COALESCE(MAX(id), 0) + 1 FROM script")).scalar()
        bind.execute(
            sa.text(
                "INSERT INTO script (id, code, name, type, learning_font_size, show_in_app) "
                "VALUES (:i, :c, 'Tengwar', 'alphabet', 1.0, true)"
            ),
            {"i": script_id, "c": SCRIPT},
        )
        if bind.dialect.name == "postgresql":
            # Where the column does draw from a sequence, move it past the new row.
            bind.execute(
                sa.text(
                    "SELECT setval(pg_get_serial_sequence('script', 'id'), :i) "
                    "WHERE pg_get_serial_sequence('script', 'id') IS NOT NULL"
                ),
                {"i": script_id},
            )
    # After the scripts Elvish has (Latin): learned second, never the default.
    bind.execute(
        sa.text(
            """
            INSERT INTO language_script (language_code, script_id, is_default, is_pronunciation, learning_order)
            SELECT :l, :s, false, false,
                   COALESCE((SELECT MAX(learning_order) FROM language_script WHERE language_code = :l), 0) + 1
            WHERE NOT EXISTS (SELECT 1 FROM language_script WHERE language_code = :l AND script_id = :s)
            """
        ),
        {"l": LANGUAGE, "s": script_id},
    )
    bind.execute(
        sa.text(
            """
            INSERT INTO lemma_script (lemma_id, script_id, text)
            SELECT ls.lemma_id, :s, ls.text
            FROM lemma_script ls
            JOIN lemma l ON l.id = ls.lemma_id AND l.language_code = :l
            JOIN language_script d
              ON d.language_code = :l AND d.script_id = ls.script_id AND d.is_default
            WHERE NOT EXISTS (SELECT 1 FROM lemma_script t WHERE t.lemma_id = ls.lemma_id AND t.script_id = :s)
            """
        ),
        {"l": LANGUAGE, "s": script_id},
    )


def remove_tengwar(bind) -> None:
    script_id = bind.execute(sa.text("SELECT id FROM script WHERE code = :c"), {"c": SCRIPT}).scalar()
    if script_id is None:
        return
    cards = "SELECT id FROM user_lemma_script WHERE script_id = :s"
    bind.execute(sa.text(f"DELETE FROM exercise WHERE user_lemma_script_id IN ({cards})"), {"s": script_id})
    for table in ("user_lemma_script", "lemma_script", "language_script"):
        bind.execute(sa.text(f"DELETE FROM {table} WHERE script_id = :s"), {"s": script_id})
    bind.execute(sa.text("DELETE FROM script WHERE id = :s"), {"s": script_id})


def upgrade() -> None:
    add_tengwar(op.get_bind())


def downgrade() -> None:
    remove_tengwar(op.get_bind())
