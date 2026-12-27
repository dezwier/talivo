"""Merge duplicate concepts of the vocab catalogue, and refill the packs afterwards.

Two concepts that teach the same meaning (found by reading the catalogue; the lists are files
under ``app/data/concept_merges/``: ``keep_id, drop_id`` and what each says) become one:

- a learner's progress on the dropped card moves to the kept card, per language and script;
  where the learner has both, the further one stays and the exercises of the other join it;
- a translation only the dropped card has moves to the kept card;
- the dropped card leaves user decks in favour of the kept one, and is deleted with the rest
  of what it owns: the rows concept_service/deletion.py removes, but not the image and audio
  files, which stay in storage (an environment may share its storage with another one that
  still has the card).

``refill_packs`` then closes the gaps: the cards of all vocab packs, in their order, fill the
packs 100 at a time again, so each level takes its last cards from the start of the next and
only the very last pack ends short. ``renumber_language_orders`` does the same for a language
with an order of its own (pack_view.py): places run 1..n again, new cards of the level last.
"""
from __future__ import annotations

import re
from typing import Any

import sqlalchemy as sa

from app.services.concept_service.cefr_topics import CEFR_BANDS
from app.services.pack_view import PACK_SIZE, forget_ordered_languages

_PACK = re.compile(r"^(A1|A2|B1|B2|C1|C2)\.(\d+)\s+Vocab$", re.IGNORECASE)


def vocab_packs(bind) -> list[tuple[str, int, int]]:
    """(band, pack number, topic id) of every public vocab pack, in learning order."""
    rows = bind.execute(sa.text("SELECT id, name FROM topic WHERE visibility = 'public' AND word_type = 'words'")).fetchall()
    packs = []
    for topic_id, name in rows:
        match = _PACK.match((name or "").strip())
        if match:
            packs.append((match.group(1).upper(), int(match.group(2)), int(topic_id)))
    return sorted(packs, key=lambda pack: (CEFR_BANDS.index(pack[0]), pack[1]))


def _exists(bind, concept_id: int) -> bool:
    return bind.execute(sa.text("SELECT 1 FROM concept WHERE id = :id"), {"id": concept_id}).first() is not None


def _move_progress(bind, from_lemma: int, to_lemma: int) -> None:
    rows = bind.execute(
        sa.text("SELECT id, user_id, script_id, leitner_bin FROM user_lemma_script WHERE lemma_id = :lemma"),
        {"lemma": from_lemma},
    ).fetchall()
    for row_id, user_id, script_id, leitner_bin in rows:
        kept = bind.execute(
            sa.text(
                "SELECT id, leitner_bin FROM user_lemma_script "
                "WHERE lemma_id = :lemma AND user_id = :user AND script_id = :script ORDER BY id"
            ),
            {"lemma": to_lemma, "user": user_id, "script": script_id},
        ).first()
        if kept is None:
            bind.execute(sa.text("UPDATE user_lemma_script SET lemma_id = :lemma WHERE id = :id"), {"lemma": to_lemma, "id": row_id})
            continue
        if (leitner_bin or 0) > (kept[1] or 0):
            further = bind.execute(
                sa.text("SELECT leitner_bin, next_review_at, last_review_time, graduated_at FROM user_lemma_script WHERE id = :id"),
                {"id": row_id},
            ).first()
            bind.execute(
                sa.text(
                    "UPDATE user_lemma_script SET leitner_bin = :bin, next_review_at = :next, "
                    "last_review_time = :last, graduated_at = :graduated WHERE id = :id"
                ),
                {"bin": further[0], "next": further[1], "last": further[2], "graduated": further[3], "id": kept[0]},
            )
        bind.execute(
            sa.text("UPDATE exercise SET user_lemma_script_id = :kept WHERE user_lemma_script_id = :dropped"),
            {"kept": kept[0], "dropped": row_id},
        )
        bind.execute(sa.text("DELETE FROM user_lemma_script WHERE id = :id"), {"id": row_id})


def _delete_rows(bind, concept_id: int) -> None:
    """Delete the concept with its lemmas and what hangs on them; files in storage stay."""
    of_lemmas = "(SELECT id FROM lemma WHERE concept_id = :id)"
    for statement in (
        f"UPDATE exercise SET user_lemma_script_id = NULL WHERE user_lemma_script_id IN "
        f"(SELECT id FROM user_lemma_script WHERE lemma_id IN {of_lemmas})",
        f"DELETE FROM user_lemma_script WHERE lemma_id IN {of_lemmas}",
        f"DELETE FROM grammar_breakdown WHERE lemma_id IN {of_lemmas}",
        f"DELETE FROM lemma_audio WHERE lemma_id IN {of_lemmas}",
        f"DELETE FROM lemma_version WHERE lemma_id IN {of_lemmas}",
        f"DELETE FROM lemma_script WHERE lemma_id IN {of_lemmas}",
        f"DELETE FROM lemma_word WHERE lemma_id IN {of_lemmas}",
        "DELETE FROM lemma WHERE concept_id = :id",
        "DELETE FROM concept_image WHERE concept_id = :id",
        "DELETE FROM concept_topic WHERE concept_id = :id",
        "DELETE FROM user_notification WHERE concept_id = :id",
        "DELETE FROM card_setup_state WHERE concept_id = :id",
        "DELETE FROM concept WHERE id = :id",
    ):
        bind.execute(sa.text(statement), {"id": concept_id})


def merge_concepts(bind, rows: list[dict[str, Any]]) -> int:
    """Merge each ``drop_id`` into its ``keep_id``. A pair with a card that is not there (a
    second run, another database) is skipped. Returns how many pairs were merged."""
    pack_topics = [topic_id for _, _, topic_id in vocab_packs(bind)] or [0]
    merged = 0
    for row in rows:
        keep, drop = int(row["keep_id"]), int(row["drop_id"])
        if keep == drop or not _exists(bind, keep) or not _exists(bind, drop):
            continue
        lemmas = bind.execute(
            sa.text("SELECT id, language_code FROM lemma WHERE concept_id = :concept ORDER BY id"), {"concept": drop}
        ).fetchall()
        for lemma_id, language in lemmas:
            kept = bind.execute(
                sa.text("SELECT min(id) FROM lemma WHERE concept_id = :concept AND language_code = :language"),
                {"concept": keep, "language": language},
            ).scalar()
            if kept is None:
                bind.execute(sa.text("UPDATE lemma SET concept_id = :concept WHERE id = :id"), {"concept": keep, "id": lemma_id})
            else:
                _move_progress(bind, int(lemma_id), int(kept))
        bind.execute(
            sa.text(
                "UPDATE concept_topic SET concept_id = :keep WHERE concept_id = :drop AND topic_id NOT IN :packs "
                "AND topic_id NOT IN (SELECT topic_id FROM concept_topic WHERE concept_id = :keep)"
            ).bindparams(sa.bindparam("packs", expanding=True)),
            {"keep": keep, "drop": drop, "packs": pack_topics},
        )
        bind.execute(sa.text("UPDATE user_notification SET concept_id = :keep WHERE concept_id = :drop"), {"keep": keep, "drop": drop})
        _delete_rows(bind, drop)
        merged += 1
    return merged


def refill_packs(bind) -> int:
    """Fill the vocab packs 100 at a time again, in the order their cards have now. A card that
    changes level gets that level as its ``cefr``. Returns how many cards changed pack."""
    packs = vocab_packs(bind)
    if not packs:
        return 0
    index = {topic_id: i for i, (_, _, topic_id) in enumerate(packs)}
    rows = bind.execute(
        sa.text("SELECT concept_id, topic_id, position FROM concept_topic WHERE topic_id IN :topics").bindparams(
            sa.bindparam("topics", expanding=True)
        ),
        {"topics": list(index)},
    ).fetchall()
    cards = sorted(rows, key=lambda r: (index[r[1]], r[2] is None, r[2] or 0, r[0]))
    moved = 0
    for i, (concept_id, topic_id, position) in enumerate(cards):
        band, _, target = packs[min(i // PACK_SIZE, len(packs) - 1)]
        place = i - min(i // PACK_SIZE, len(packs) - 1) * PACK_SIZE + 1
        if target == topic_id and place == position:
            continue
        bind.execute(
            sa.text("UPDATE concept_topic SET topic_id = :target, position = :place WHERE concept_id = :concept AND topic_id = :topic"),
            {"target": target, "place": place, "concept": concept_id, "topic": topic_id},
        )
        if target != topic_id:
            moved += 1
            if band != packs[index[topic_id]][0]:
                bind.execute(sa.text("UPDATE concept SET cefr = :band WHERE id = :id"), {"band": band, "id": concept_id})
    return moved


def place_unplaced_cards(bind) -> int:
    """A vocab pack's cards without a position (added to the pack by hand) take the free
    positions of their level: the gaps in its packs, in learning order, so no card moves but
    these. One without a free position in its level stays where it is. Returns how many got a
    position."""
    packs = vocab_packs(bind)
    placed = 0
    for band in dict.fromkeys(band for band, _, _ in packs):
        topics = [topic_id for b, _, topic_id in packs if b == band]
        rows = bind.execute(
            sa.text("SELECT concept_id, topic_id, position FROM concept_topic WHERE topic_id IN :topics").bindparams(
                sa.bindparam("topics", expanding=True)
            ),
            {"topics": topics},
        ).fetchall()
        taken = {(int(topic_id), int(position)) for _, topic_id, position in rows if position is not None}
        free = [(topic_id, place) for topic_id in topics for place in range(1, PACK_SIZE + 1) if (topic_id, place) not in taken]
        unplaced = sorted((topics.index(int(topic_id)), int(concept_id), int(topic_id)) for concept_id, topic_id, position in rows if position is None)
        for (_, concept_id, topic_id), (target, place) in zip(unplaced, free):
            bind.execute(
                sa.text("UPDATE concept_topic SET topic_id = :target, position = :place WHERE concept_id = :concept AND topic_id = :topic"),
                {"target": target, "place": place, "concept": concept_id, "topic": topic_id},
            )
            placed += 1
    return placed


def renumber_language_orders(bind) -> int:
    """For every language with an order of its own: the places of each level run 1..n again
    over the cards the level has now, in the order they had; cards without a place (new to the
    level) follow in the shared order. Returns how many levels were renumbered."""
    packs = vocab_packs(bind)
    index = {topic_id: i for i, (_, _, topic_id) in enumerate(packs)}
    levels = bind.execute(sa.text("SELECT DISTINCT language_code, band FROM pack_language_order")).fetchall()
    for language, band in levels:
        topics = [topic_id for b, _, topic_id in packs if b == band.upper()]
        if not topics:
            continue
        rows = bind.execute(
            sa.text(
                "SELECT l.concept_id, min(l.pack_place), ct.topic_id, ct.position FROM lemma l "
                "JOIN concept_topic ct ON ct.concept_id = l.concept_id "
                "WHERE l.language_code = :language AND ct.topic_id IN :topics "
                "GROUP BY l.concept_id, ct.topic_id, ct.position"
            ).bindparams(sa.bindparam("topics", expanding=True)),
            {"language": language, "topics": topics},
        ).fetchall()
        cards = sorted(rows, key=lambda r: (r[1] is None, r[1] or 0, index[r[2]], r[3] or 0, r[0]))
        for place, (concept_id, _, _, _) in enumerate(cards, start=1):
            bind.execute(
                sa.text(
                    "UPDATE lemma SET pack_place = :place WHERE concept_id = :concept AND language_code = :language "
                    "AND (pack_place IS NULL OR pack_place <> :place)"
                ),
                {"place": place, "concept": concept_id, "language": language},
            )
    forget_ordered_languages()
    return len(levels)
