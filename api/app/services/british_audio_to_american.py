"""Give the British English clips, spoken by the American voice, to American English.

Until 2026-12-15 British English (``en``) was spoken by Google's American voice
(``en-US-Neural2-D``, the one American English ``us`` has); now it has a British one
(``audio_service``). Its clips say the words in an American accent. This copies each one to
the American lemma of the same concept that shows the same text (case aside: "dog" and "Dog"
sound alike), where that lemma has no clip of it yet, then removes every British clip. The
British ones are then made again with the British voice on first play
(``POST /lemma-audio/generate``), not all at once.

    python -m app.services.british_audio_to_american            # dry run: counts
    python -m app.services.british_audio_to_american --apply

Safe to run again: copied clips are skipped and removed ones are gone. ``--apply`` needs the
place the API serves media from: the R2 credentials, or (staging) its ASSETS_PATH volume.
"""
from __future__ import annotations

import argparse
import logging
from dataclasses import dataclass

from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import engine
from app.models.models import Lemma, LemmaAudio, LemmaScript, LemmaVersion
from app.services.lemma_service.audio_clips import clip_bytes, delete_clips, get_clip, store_clip, text_key
from app.services.lemma_service.versions import parse_content
from app.services.object_storage import object_storage_enabled

logger = logging.getLogger(__name__)

BRITISH = "en"
AMERICAN = "us"


@dataclass(frozen=True)
class Copy:
    clip: LemmaAudio  # a British clip
    lemma_id: int  # the American lemma that gets it
    text: str  # the American text it says


def _texts(session: Session, lemma_ids: list[int]) -> dict[int, set[str]]:
    """Lemma id -> every text it can show: its script texts and those of its versions."""
    out: dict[int, set[str]] = {}
    if not lemma_ids:
        return out
    for lemma_id, text in session.exec(
        select(LemmaScript.lemma_id, LemmaScript.text).where(LemmaScript.lemma_id.in_(lemma_ids))
    ).all():
        if (text or "").strip():
            out.setdefault(int(lemma_id), set()).add(text.strip())
    for version in session.exec(select(LemmaVersion).where(LemmaVersion.lemma_id.in_(lemma_ids))).all():
        for text in (parse_content(version).get("scripts") or {}).values():
            if isinstance(text, str) and text.strip():
                out.setdefault(int(version.lemma_id), set()).add(text.strip())
    return out


def plan(session: Session) -> tuple[list[LemmaAudio], list[Copy]]:
    """The British clips, and the copies to make for American lemmas."""
    rows = session.exec(
        select(LemmaAudio, Lemma.concept_id)
        .join(Lemma, Lemma.id == LemmaAudio.lemma_id)
        .where(Lemma.language_code == BRITISH)
        .order_by(LemmaAudio.lemma_id, LemmaAudio.text_key)
    ).all()
    clips = [clip for clip, _ in rows]
    concepts = sorted({int(concept_id) for _, concept_id in rows})
    american: dict[int, list[int]] = {}
    if concepts:
        for lemma_id, concept_id in session.exec(
            select(Lemma.id, Lemma.concept_id).where(Lemma.language_code == AMERICAN, Lemma.concept_id.in_(concepts))
        ).all():
            american.setdefault(int(concept_id), []).append(int(lemma_id))
    british_texts = _texts(session, sorted({clip.lemma_id for clip in clips}))
    american_texts = _texts(session, sorted({i for ids in american.values() for i in ids}))

    copies: list[Copy] = []
    for clip, concept_id in rows:
        said = next((t for t in british_texts.get(clip.lemma_id, ()) if text_key(t) == clip.text_key), None)
        if said is None:
            continue  # the text it says is no longer shown anywhere
        for lemma_id in american.get(int(concept_id), []):
            for text in sorted(american_texts.get(lemma_id, ())):
                if text.casefold() == said.casefold() and get_clip(session, lemma_id, text) is None:
                    copies.append(Copy(clip, lemma_id, text))
    return clips, copies


def run(apply: bool = False) -> dict[str, int]:
    """Counts: British clips, copies to make (``copied`` / ``missing`` bytes with ``apply``),
    and with ``apply`` the British lemmas whose clips were removed."""
    with Session(engine) as session:
        clips, copies = plan(session)
        counts = {"british_clips": len(clips), "copies": len(copies)}
        if not apply:
            return counts
        made: set[tuple[int, str]] = set()
        counts.update(copied=0, missing=0)
        for copy in copies:
            if (copy.lemma_id, text_key(copy.text)) in made:
                continue  # two British clips for one American text: the first one wins
            audio = clip_bytes(copy.clip)
            if not audio:
                counts["missing"] += 1
                logger.warning("British clip %s has no file", copy.clip.asset_path)
                continue
            store_clip(session, copy.lemma_id, copy.text, audio)
            made.add((copy.lemma_id, text_key(copy.text)))
            counts["copied"] += 1
        session.commit()

        british = sorted({clip.lemma_id for clip in clips})
        delete_clips(session, british)
        for lemma in session.exec(select(Lemma).where(Lemma.id.in_(british))).all() if british else []:
            lemma.audio_mtime = None
            session.add(lemma)
        session.commit()
        counts["british_lemmas_cleared"] = len(british)
        return counts


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--apply", action="store_true", help="copy and remove (default: only count)")
    args = parser.parse_args()
    if args.apply and not (object_storage_enabled() or settings.assets_path):
        parser.error("--apply needs the media store: set the R2 credentials (or ASSETS_PATH on staging)")
    logging.basicConfig(level=logging.INFO)
    counts = run(apply=args.apply)
    print(", ".join(f"{k}: {v}" for k, v in counts.items()) + ("" if args.apply else " (dry run)"))


if __name__ == "__main__":
    main()
