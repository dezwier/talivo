"""Japanese, Korean, the Cyrillic languages and Greek are written in Latin letters one way:
respelled from their own script by ``app.utils.romanize`` (the same code new words go through).
A word the code cannot read (Japanese without hiragana) keeps what it had. Not undone by a
downgrade: the old spellings followed no standard and are not kept."""

from collections import defaultdict

import sqlalchemy as sa

from alembic import op
from app.utils.romanize import respell as respell_word
from app.utils.text_utils import ensure_capitalized

revision = "231_respell_computed_romanization"
down_revision = "230_respell_geez_romanization"
branch_labels = None
depends_on = None

# As romanization.yaml named them when this ran.
METHODS = {"jp": "kana", "ko": "hangul", "el": "greek", "ag": "greek",
           **dict.fromkeys(("ru", "uk", "be", "bg", "mk", "kk", "ky", "tg", "mn", "cu"), "cyrillic")}

_ROWS = """
    SELECT l.language_code, x.lemma_id, x.script_id, s.code, x.text
    FROM lemma l
    JOIN lemma_script x ON x.lemma_id = l.id
    JOIN script s ON s.id = x.script_id
    WHERE l.language_code IN :languages
"""


def respell(bind) -> int:
    """Respell every such word on ``bind``; how many changed."""
    query = sa.text(_ROWS).bindparams(sa.bindparam("languages", expanding=True))
    words: dict[tuple[str, int], dict[str, tuple[int, str]]] = defaultdict(dict)
    for language, lemma_id, script_id, code, text in bind.execute(query, {"languages": list(METHODS)}).fetchall():
        words[(language, lemma_id)][code] = (script_id, text or "")
    changed = 0
    for (language, lemma_id), scripts in words.items():
        if "latin_translit" not in scripts:
            continue
        script_id, latin = scripts["latin_translit"]
        respelled = respell_word(METHODS[language], language, {c: t for c, (_, t) in scripts.items()}, hint=latin)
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
