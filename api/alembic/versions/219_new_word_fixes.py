"""Two of 218's new words were pack words already, spelled another way: they become new ones.

218 compared its words with the packs' letter for letter, so it missed two:
- o'clock (A1.3, position 61): A1.3 has o’clock (curly apostrophe) at position 64. It becomes
  "sunset" (clock and time of day).
- realise (A1.8, position 11): A2.10 has realize. It becomes "memorise" (thinking and knowledge).
Neither new word is in a pack, however spelled. Translations made for the old word, if any, are
deleted (with any progress on them), so the nightly jobs make the new word's.

Found by pack, slot, word and level, as 218 left them. A slot that does not hold that word (218
found nothing to do there) is left as it is.

The downgrade changes nothing.

Revision ID: 219_new_word_fixes
Revises: 218_pack_twins
"""

import sqlalchemy as sa

from alembic import op

revision = "219_new_word_fixes"
down_revision = "218_pack_twins"
branch_labels = None
depends_on = None

# (pack, position, the word 218 put there) -> (term, word type, description, example).
FIXES = {
    ("A1.3 Vocab", 61, "o'clock"): (
        "sunset", "noun", "the time in the evening when the sun goes down",
        "We sat on the beach and watched the sunset.",
    ),
    ("A1.8 Vocab", 11, "realise"): (
        "memorise", "verb", "to learn something so well that you can remember it exactly",
        "I need to memorise these new words before the test tomorrow.",
    ),
}


def _card(bind, pack: str, position: int, old_term: str):
    row = bind.execute(
        sa.text(
            "SELECT c.id FROM concept c JOIN concept_topic ct ON ct.concept_id = c.id "
            "JOIN topic t ON t.id = ct.topic_id "
            "WHERE t.name = :pack AND t.visibility = 'public' AND ct.position = :position "
            "AND c.term = :term AND c.cefr = 'A1'"
        ),
        {"pack": pack, "position": position, "term": old_term},
    ).first()
    return None if row is None else int(row[0])


def _drop_lemmas(bind, concept_id: int) -> None:
    lemma_ids = [row[0] for row in bind.execute(sa.text("SELECT id FROM lemma WHERE concept_id = :c"), {"c": concept_id})]
    if not lemma_ids:
        return
    ids = sa.bindparam("ids", expanding=True)
    bind.execute(
        sa.text(
            "UPDATE exercise SET user_lemma_script_id = NULL WHERE user_lemma_script_id IN "
            "(SELECT id FROM user_lemma_script WHERE lemma_id IN :ids)"
        ).bindparams(ids),
        {"ids": lemma_ids},
    )
    for statement in (
        "DELETE FROM user_lemma_script WHERE lemma_id IN :ids",
        "DELETE FROM grammar_breakdown WHERE lemma_id IN :ids",
        "DELETE FROM lemma_version WHERE lemma_id IN :ids",
        "DELETE FROM lemma_audio WHERE lemma_id IN :ids",
        "UPDATE content_report SET lemma_source_id = NULL WHERE lemma_source_id IN :ids",
        "UPDATE content_report SET lemma_target_id = NULL WHERE lemma_target_id IN :ids",
        "DELETE FROM lemma_script WHERE lemma_id IN :ids",
        "DELETE FROM lemma_word WHERE lemma_id IN :ids",
        "DELETE FROM lemma WHERE id IN :ids",
    ):
        bind.execute(sa.text(statement).bindparams(sa.bindparam("ids", expanding=True)), {"ids": lemma_ids})


def fix(bind) -> int:
    """How many slots got their new word (0: none held 218's word)."""
    fixed = 0
    for (pack, position, old_term), (term, word_type, description, example) in FIXES.items():
        concept_id = _card(bind, pack, position, old_term)
        if concept_id is None:
            continue
        _drop_lemmas(bind, concept_id)
        bind.execute(
            sa.text(
                "UPDATE concept SET term = :term, word_type = :word_type, description = :description, "
                "example_sentence = :example WHERE id = :c"
            ),
            {"term": term, "word_type": word_type, "description": description, "example": example,
             "c": concept_id},
        )
        fixed += 1
    return fixed


def upgrade() -> None:
    fix(op.get_bind())


def downgrade() -> None:
    """The new words stay."""
