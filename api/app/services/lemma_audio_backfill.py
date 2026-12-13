"""Make again the lemma clips that may say an outdated text.

Before clips were kept per spoken text (migration 197, lemma_service/audio_clips.py) a lemma
had one clip, and nothing recorded what it said. The migration kept a clip only when its lemma
had not changed since it was made, or changed without its text changing. The others, clips
older than an edit or regeneration that may have changed the text, are no longer served: the lemma still has ``audio_mtime`` but no clip of its
canonical spoken text. This lists them, and with ``--apply`` makes each one (one Google TTS
call per lemma). Without it they are made one by one, on first play.

    python -m app.services.lemma_audio_backfill            # dry run: counts per language
    python -m app.services.lemma_audio_backfill --apply [--limit N]

Safe to run again: a lemma whose clip was made is no longer listed. ``--apply`` needs the
place the API serves media from: the R2 credentials, or (staging) its ASSETS_PATH volume. From
a machine with only the database URL the clips would land on its own disk and never play.
"""
from __future__ import annotations

import argparse
import logging
from collections import Counter
from typing import Optional

from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import engine
from app.models.models import Lemma
from app.services.audio_service import generate_and_store_lemma_audio, language_has_tts_support
from app.services.lemma_service.audio_clips import clips_for, spoken_texts
from app.services.object_storage import object_storage_enabled

logger = logging.getLogger(__name__)

_CHUNK = 1000


def outdated_lemma_ids(session: Session) -> list[int]:
    """Lemmas that had audio but have no clip of their canonical spoken text (in a language
    TTS can speak), by id."""
    rows = session.exec(
        select(Lemma.id, Lemma.language_code).where(Lemma.audio_mtime.isnot(None)).order_by(Lemma.id)
    ).all()
    ids = [int(lemma_id) for lemma_id, language in rows if language_has_tts_support(language or "")]
    out: list[int] = []
    for start in range(0, len(ids), _CHUNK):
        chunk = ids[start:start + _CHUNK]
        texts = spoken_texts(session, chunk, order=[], versions={})  # canonical: no version overlay
        have = clips_for(session, texts)
        out.extend(lemma_id for lemma_id in chunk if lemma_id in texts and lemma_id not in have)
    return out


def run(apply: bool = False, limit: Optional[int] = None) -> dict[str, int]:
    """Outdated clips per language (``"total"`` too); with ``apply``, each is made again
    (``"made"``; a failure is logged, counted under ``"errors"``, and the run goes on)."""
    with Session(engine) as session:
        ids = outdated_lemma_ids(session)
        if limit is not None:
            ids = ids[:limit]
        counts: Counter[str] = Counter()
        for start in range(0, len(ids), _CHUNK):
            chunk = ids[start:start + _CHUNK]
            for lemma in session.exec(select(Lemma).where(Lemma.id.in_(chunk)).order_by(Lemma.id)).all():
                counts[lemma.language_code] += 1
                if not apply:
                    continue
                try:
                    generate_and_store_lemma_audio(session, lemma)
                    session.commit()
                    counts["made"] += 1
                except Exception as e:
                    session.rollback()
                    counts["errors"] += 1
                    logger.warning("Audio for lemma %s failed: %s", lemma.id, e)
        counts["total"] = len(ids)
        return dict(counts)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--apply", action="store_true", help="make the clips (default: only count them)")
    parser.add_argument("--limit", type=int, default=None, help="at most this many lemmas")
    args = parser.parse_args()
    if args.apply and not (object_storage_enabled() or settings.assets_path):
        parser.error("--apply needs the media store: set the R2 credentials (or ASSETS_PATH on staging)")
    logging.basicConfig(level=logging.INFO)
    counts = run(apply=args.apply, limit=args.limit)
    extra = {"total", "made", "errors"}
    for language in sorted(k for k in counts if k not in extra):
        print(f"{language}: {counts[language]}")
    print(f"outdated clips: {counts['total']}" + (
        f", made: {counts.get('made', 0)}, errors: {counts.get('errors', 0)}" if args.apply else " (dry run)"
    ))


if __name__ == "__main__":
    main()
