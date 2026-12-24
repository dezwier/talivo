"""Amharic and Tigrinya words are written in Latin letters one way: respelled from their Ge'ez
spelling by ``app.utils.geez_romanize`` (the same code new words go through), with the
romanization they had read only for doubled consonants and silent vowels. Words with a sign the
code does not know keep what they had. Not undone by a downgrade: the old spellings followed no
standard and are not kept."""

import sqlalchemy as sa

from alembic import op
from app.utils.geez_romanize import romanize
from app.utils.text_utils import ensure_capitalized

revision = "230_respell_geez_romanization"
down_revision = "229_symbol_cards"
branch_labels = None
depends_on = None

_ROWS = """
    SELECT latin.lemma_id, latin.script_id, geez.text, latin.text
    FROM lemma l
    JOIN lemma_script geez ON geez.lemma_id = l.id
    JOIN script gs ON gs.id = geez.script_id AND gs.code = 'geez'
    JOIN lemma_script latin ON latin.lemma_id = l.id
    JOIN script ls ON ls.id = latin.script_id AND ls.code = 'latin_translit'
    WHERE l.language_code IN ('am', 'ti')
"""


def respell(bind) -> int:
    """Respell every such word on ``bind``; how many changed."""
    changed = 0
    for lemma_id, script_id, geez, latin in bind.execute(sa.text(_ROWS)).fetchall():
        respelled = romanize(geez or "", hint=latin)
        if not respelled:
            continue
        respelled = ensure_capitalized(respelled)
        if respelled != latin:
            bind.execute(
                sa.text("UPDATE lemma_script SET text = :text WHERE lemma_id = :lemma AND script_id = :script"),
                {"text": respelled, "lemma": lemma_id, "script": script_id},
            )
            changed += 1
    return changed


def upgrade() -> None:
    respell(op.get_bind())


def downgrade() -> None:
    pass
