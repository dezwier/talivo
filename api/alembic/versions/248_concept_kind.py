"""A kind on every card: words or sentences, where it lives (topic.word_type says the same of a
deck). A card takes the kind of its decks; one in no deck goes by its format, a part of speech
making it a word. A card in decks of both kinds has no answer, so the migration stops and names
the decks (scripts/report_kind_straddlers.py counts them beforehand).

Revision ID: 248_concept_kind
Revises: 247_cards_back_in_their_packs
"""

import sqlalchemy as sa

from alembic import op

revision = "248_concept_kind"
down_revision = "247_cards_back_in_their_packs"
branch_labels = None
depends_on = None

# A deck without a kind is a sentences deck.
_STRADDLERS = sa.text(
    """
    SELECT sentences.id, sentences.name, COUNT(DISTINCT in_sentences.concept_id)
    FROM concept_topic AS in_sentences
    JOIN topic AS sentences ON sentences.id = in_sentences.topic_id
    JOIN concept_topic AS in_words ON in_words.concept_id = in_sentences.concept_id
    JOIN topic AS words ON words.id = in_words.topic_id
    WHERE COALESCE(sentences.word_type, 'sentences') <> 'words' AND words.word_type = 'words'
    GROUP BY sentences.id, sentences.name
    ORDER BY sentences.id
    """
)

_IN_WORDS_DECK = sa.text(
    """
    UPDATE concept SET kind = 'words'
    WHERE id IN (
        SELECT concept_topic.concept_id
        FROM concept_topic
        JOIN topic ON topic.id = concept_topic.topic_id
        WHERE topic.word_type = 'words'
    )
    """
)

_WORD_IN_NO_DECK = sa.text(
    """
    UPDATE concept SET kind = 'words'
    WHERE TRIM(word_type) <> ''
      AND NOT EXISTS (SELECT 1 FROM concept_topic WHERE concept_topic.concept_id = concept.id)
    """
)


def backfill_kinds(bind) -> int:
    """Make the words among the cards `words` (the rest keep the column's `sentences`); returns how many."""
    straddlers = bind.execute(_STRADDLERS).all()
    if straddlers:
        decks = ", ".join(f"deck {deck_id} {name!r} ({cards})" for deck_id, name, cards in straddlers)
        raise RuntimeError(f"Cards in both a sentences deck and a words deck: {decks}")
    return sum(bind.execute(update).rowcount for update in (_IN_WORDS_DECK, _WORD_IN_NO_DECK))


def upgrade() -> None:
    op.add_column("concept", sa.Column("kind", sa.String(), nullable=False, server_default="sentences"))
    op.add_column("concept", sa.Column("kind_suggestion", sa.String(), nullable=True))
    op.add_column(
        "concept", sa.Column("needs_classification", sa.Boolean(), nullable=False, server_default=sa.false())
    )
    op.create_index("ix_concept_kind", "concept", ["kind"])
    backfill_kinds(op.get_bind())


def downgrade() -> None:
    op.drop_index("ix_concept_kind", table_name="concept")
    op.drop_column("concept", "needs_classification")
    op.drop_column("concept", "kind_suggestion")
    op.drop_column("concept", "kind")
