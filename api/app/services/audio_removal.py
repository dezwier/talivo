"""Remove the audio clips of listed cards in one language, so the app makes them again from the
text now shown (lemma_service/audio_clips.py: a card without a clip gets one on first play).

Used by the lemma quality control (.claude/skills/lemma-quality-control): a clip that was
listened to and does not clearly say the word on its card is removed. The lists are files under
``app/data/audio_removals/``: ``language, concept_id, word, heard``.
"""
from __future__ import annotations

from typing import Any

import sqlalchemy as sa
from sqlmodel import Session

from app.services.lemma_service.audio_clips import delete_clips


def remove_clips(bind, rows: list[dict[str, Any]]) -> int:
    """Remove every clip (rows, and files best effort) of the listed cards' lemmas in their
    language. Returns how many lemmas had a clip. A card without a lemma or a clip is skipped."""
    removed = 0
    for row in rows:
        lemma_ids = [
            int(lemma_id)
            for (lemma_id,) in bind.execute(
                sa.text(
                    "SELECT DISTINCT l.id FROM lemma l JOIN lemma_audio a ON a.lemma_id = l.id "
                    "WHERE l.concept_id = :concept AND l.language_code = :language"
                ),
                {"concept": int(row["concept_id"]), "language": row["language"]},
            ).fetchall()
        ]
        if not lemma_ids:
            continue
        with Session(bind=bind) as session:
            delete_clips(session, lemma_ids)
            session.flush()
        bind.execute(
            sa.text("UPDATE lemma SET audio_mtime = NULL WHERE id IN :ids").bindparams(sa.bindparam("ids", expanding=True)),
            {"ids": lemma_ids},
        )
        removed += len(lemma_ids)
    return removed
