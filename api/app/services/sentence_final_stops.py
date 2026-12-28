"""A sentence card does not end in a full stop: "Avontuur is op zichzelf de moeite waard", not
"... waard.". A question mark, an exclamation mark and an ellipsis stay.

``without_final_stop`` (text_utils) is the rule; ``strip_final_stops`` applies it to the cards that are there
(migration 250), in every script, in the model versions of each lemma, and moves each clip to the
key of the text now shown, so no clip is made again for a full stop.
"""
from __future__ import annotations

import json

import sqlalchemy as sa

from app.services.lemma_service.audio_clips import text_key
from app.utils.text_utils import without_final_stop

_SENTENCE_LEMMAS = "SELECT lemma.id FROM lemma JOIN concept ON concept.id = lemma.concept_id WHERE concept.kind = 'sentences'"


def _move_clip(bind, lemma_id: int, old: str, new: str) -> int:
    """The clip of ``old`` becomes the clip of ``new``, unless ``new`` has one."""
    keys = {"lemma": lemma_id, "old": text_key(old), "new": text_key(new)}
    return bind.execute(
        sa.text(
            "UPDATE lemma_audio SET text_key = :new WHERE lemma_id = :lemma AND text_key = :old AND NOT EXISTS "
            "(SELECT 1 FROM lemma_audio other WHERE other.lemma_id = :lemma AND other.text_key = :new)"
        ),
        keys,
    ).rowcount


def strip_final_stops(bind) -> tuple[int, int, int]:
    """Take the final full stop off every text of every sentence card. Returns how many texts
    shown changed, how many model versions, and how many clips moved with their text."""
    texts = versions = clips = 0
    rows = bind.execute(
        sa.text(f"SELECT lemma_id, script_id, text FROM lemma_script WHERE lemma_id IN ({_SENTENCE_LEMMAS})")
    ).all()
    for lemma_id, script_id, text in rows:
        new = without_final_stop(text)
        if new == text or not new:
            continue
        bind.execute(
            sa.text("UPDATE lemma_script SET text = :text WHERE lemma_id = :lemma AND script_id = :script"),
            {"text": new, "lemma": lemma_id, "script": script_id},
        )
        clips += _move_clip(bind, lemma_id, text, new)
        texts += 1
    rows = bind.execute(
        sa.text(f"SELECT lemma_id, model, content FROM lemma_version WHERE lemma_id IN ({_SENTENCE_LEMMAS})")
    ).all()
    for lemma_id, model, content in rows:
        try:
            data = json.loads(content)
        except (TypeError, ValueError):
            continue
        scripts = data.get("scripts") if isinstance(data, dict) else None
        if not isinstance(scripts, dict):
            continue
        changed = False
        for script_id, text in scripts.items():
            new = without_final_stop(text) if isinstance(text, str) else text
            if new == text or not new:
                continue
            scripts[script_id] = new
            clips += _move_clip(bind, lemma_id, text, new)
            changed = True
        if changed:
            bind.execute(
                sa.text("UPDATE lemma_version SET content = :content WHERE lemma_id = :lemma AND model = :model"),
                {"content": json.dumps(data, ensure_ascii=False), "lemma": lemma_id, "model": model},
            )
            versions += 1
    return texts, versions, clips
