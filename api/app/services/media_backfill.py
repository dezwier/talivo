"""Idempotent R2 → Postgres mtime backfill (null columns only)."""
from __future__ import annotations

import logging
import re
from datetime import datetime, timezone
from typing import Any

from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, ConceptImage, Lemma
from app.services.ai_model_service import LEGACY_MODEL
from app.services.object_storage import iter_object_listings, object_storage_enabled

logger = logging.getLogger(__name__)

_CONCEPT_IMAGE = re.compile(r"^assets/(\d+)\.(?:webp|jpg)$")
_LEMMA_MP3 = re.compile(r"^assets/audio/(\d+)\.mp3$")


def _unix(modified: datetime | None) -> int:
    if modified is None:
        return int(datetime.now(timezone.utc).timestamp())
    if modified.tzinfo is None:
        modified = modified.replace(tzinfo=timezone.utc)
    return int(modified.timestamp())


def _any_null_mtime() -> bool:
    with Session(engine) as session:
        if session.exec(select(Concept.id).where(Concept.image_mtime.is_(None)).limit(1)).first():
            return True
        if session.exec(select(Lemma.id).where(Lemma.audio_mtime.is_(None)).limit(1)).first():
            return True
    return False


def backfill_media_mtimes() -> dict[str, Any]:
    """Fill null image_mtime / audio_mtime from R2 listings.

    Safe to re-run. Skips the bucket listing when every concept/lemma already
    has an mtime. Invoked via ``python -m app.services.media_backfill``, not
    FastAPI lifespan.
    """
    if not object_storage_enabled():
        return {"skipped": True}
    if not _any_null_mtime():
        return {"skipped": True, "reason": "no_null_mtimes"}
    concept_updates: dict[int, int] = {}
    lemma_updates: dict[int, int] = {}
    listed = 0
    for key, modified in iter_object_listings("assets/"):
        listed += 1
        mtime = _unix(modified)
        image = _CONCEPT_IMAGE.match(key)
        if image:
            concept_updates[int(image.group(1))] = max(mtime, concept_updates.get(int(image.group(1)), 0))
            continue
        mp3 = _LEMMA_MP3.match(key)
        if mp3:
            lemma_updates[int(mp3.group(1))] = mtime

    concepts_stamped = 0
    lemmas_stamped = 0
    chunk = 500
    with Session(engine) as session:
        concept_ids = list(concept_updates)
        for i in range(0, len(concept_ids), chunk):
            batch = concept_ids[i : i + chunk]
            rows = session.exec(
                select(Concept).where(
                    Concept.id.in_(batch),
                    Concept.image_mtime.is_(None),
                )
            ).all()
            for concept in rows:
                if concept.id is None:
                    continue
                concept.image_mtime = concept_updates[concept.id]
                session.add(concept)
                # The image at /assets/{id}.webp predates versions: gpt-5-mini's version.
                if session.get(ConceptImage, (concept.id, LEGACY_MODEL)) is None:
                    session.add(ConceptImage(
                        concept_id=concept.id, model=LEGACY_MODEL,
                        asset_path=f"/assets/{concept.id}.webp", mtime=concept.image_mtime,
                    ))
                concepts_stamped += 1
        lemma_ids = list(lemma_updates)
        for i in range(0, len(lemma_ids), chunk):
            batch = lemma_ids[i : i + chunk]
            rows = session.exec(
                select(Lemma).where(
                    Lemma.id.in_(batch),
                    Lemma.audio_mtime.is_(None),
                )
            ).all()
            for lemma in rows:
                if lemma.id is None:
                    continue
                lemma.audio_mtime = lemma_updates[lemma.id]
                session.add(lemma)
                lemmas_stamped += 1
        session.commit()
    stats = {
        "listed": listed,
        "concepts_stamped": concepts_stamped,
        "lemmas_stamped": lemmas_stamped,
    }
    logger.info("Media mtime backfill %s", stats)
    return stats


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    stats = backfill_media_mtimes()
    logger.info("media backfill done %s", stats)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
