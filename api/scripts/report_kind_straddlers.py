#!/usr/bin/env python3
"""Read-only report: sentences decks holding cards that are also in a words deck.

A card gets one kind (words or sentences), so these have to be counted before the split.

    cd api && DATABASE_URL=... python scripts/report_kind_straddlers.py
"""

from __future__ import annotations

import sys
from pathlib import Path

import sqlalchemy as sa

API_ROOT = Path(__file__).resolve().parents[1]

# A deck without a kind is a sentences deck, as in migration 248.
_QUERY = sa.text(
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


def straddlers(bind: sa.engine.Connection) -> list[tuple[int, str, int]]:
    """(sentences-deck id, deck name, number of its cards that are also in a words deck)."""
    return [(int(deck_id), name, int(cards)) for deck_id, name, cards in bind.execute(_QUERY)]


def main() -> None:
    if str(API_ROOT) not in sys.path:
        sys.path.insert(0, str(API_ROOT))
    from app.core.database import engine

    with engine.connect() as connection:
        rows = straddlers(connection)
    for deck_id, name, cards in rows:
        print(f"deck {deck_id} {name!r}: {cards}")
    # A card in two of these decks is counted once per deck.
    print(f"total: {sum(cards for _, _, cards in rows)} across {len(rows)} deck(s)")


if __name__ == "__main__":
    main()
