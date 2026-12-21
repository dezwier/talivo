"""Lemma audio keeps one clip per spoken text.

A learner sees the text of their text model's version of a lemma (``versions.py``), and an
editor can change the text, so one clip per lemma would say the wrong thing to some of them.
Each clip is a ``lemma_audio`` row (lemma, key of the text, served asset path, mtime) and its
MP3, in R2 when object storage is on, else on the assets volume. The table is the index in
both cases.

- The spoken text is the lemma's text in its language's pronunciation script when it has one,
  else in the default script, as the user is shown it (the version overlay of ``versions.py``).
- The key is of the text, not of the model: models that write the same text share a clip, and
  an edited text gets its own.
- Paths: clips from before this keep ``/assets/audio/{lemma_id}.mp3`` (migration 197); new ones
  go to ``/assets/audio/{lemma_id}/{text_key}.mp3``. A clip made again keeps its path (the ?v=
  mtime changes).
- A response's ``audio_path`` is the clip of the text it shows, None when there is none; the
  app then asks ``POST /lemma-audio/generate``, which makes it.
- ``lemma.audio_mtime`` stays the denormalized "has audio" flag (filters, admin counts): the
  newest clip's mtime, null when the lemma has no clip.
- Deleting a concept removes every clip of its lemmas: rows and files.
- A lemma made again with another word loses the clips of the old word (``delete_stale_clips``):
  when it is made (``generation.py``) and, for those changed before, at the start of each
  ``vocab_lemma`` run. Only the clip of the text now shown stays.
"""
from __future__ import annotations

import hashlib
import logging
import time
from pathlib import Path
from typing import Any, Iterable, Optional, Sequence

from sqlalchemy import delete, or_, tuple_
from sqlalchemy.exc import IntegrityError
from sqlmodel import Session, select

from app.core.exceptions import InfrastructureError
from app.models.models import LanguageScript, Lemma, LemmaAudio, LemmaScript, LemmaVersion
from app.services.object_storage import (
    delete_object,
    get_object_bytes,
    object_storage_enabled,
    public_asset_url,
    put_public_bytes,
)
from app.utils.assets_utils import ensure_concept_assets_directory

logger = logging.getLogger(__name__)

AUDIO_CONTENT_TYPE = "audio/mpeg"
_CHUNK = 1000


def text_key(text: str) -> str:
    """The key of a spoken text (migration 197 computes the same)."""
    return hashlib.sha1((text or "").strip().encode("utf-8")).hexdigest()[:16]


def legacy_asset_path(lemma_id: int) -> str:
    """Where the one clip of a lemma was stored before clips were kept per text."""
    return f"/assets/audio/{lemma_id}.mp3"


def clip_asset_path(lemma_id: int, key: str) -> str:
    return f"/assets/audio/{lemma_id}/{key}.mp3"


def _local_file(asset_path: str) -> Path:
    """The file of an /assets/... path on the assets volume (only when R2 is off)."""
    return ensure_concept_assets_directory() / asset_path.removeprefix("/assets/").lstrip("/")


def clip_url(clip: LemmaAudio) -> Optional[str]:
    return public_asset_url(clip.asset_path, version=clip.mtime)


def audio_bytes(asset_path: str) -> Optional[bytes]:
    """The MP3 at a served /assets/... path: from R2 when it is on, else the assets volume."""
    if object_storage_enabled():
        return get_object_bytes(asset_path)
    path = _local_file(asset_path)
    return path.read_bytes() if path.exists() else None


def clip_bytes(clip: LemmaAudio) -> Optional[bytes]:
    return audio_bytes(clip.asset_path)


# --- Reading ---------------------------------------------------------------------------------


def get_clip(session: Session, lemma_id: int, text: Optional[str]) -> Optional[LemmaAudio]:
    """The clip of this text of the lemma, if it was made."""
    if not (text or "").strip():
        return None
    return session.get(LemmaAudio, (lemma_id, text_key(text)))


def _ids(lemma_ids: Iterable[Any]) -> list[int]:
    return sorted({int(i) for i in lemma_ids if i is not None})


def _spoken_script_texts(session: Session, ids: Sequence[int]) -> dict[int, list[tuple[int, str]]]:
    """Lemma id -> its canonical (script id, text) in the pronunciation script, then the default."""
    out: dict[int, list[tuple[int, int, str]]] = {}
    for start in range(0, len(ids), _CHUNK):
        rows = session.exec(
            select(Lemma.id, LemmaScript.script_id, LemmaScript.text, LanguageScript.is_pronunciation)
            .join(LanguageScript, LanguageScript.language_code == Lemma.language_code)
            .join(
                LemmaScript,
                (LemmaScript.lemma_id == Lemma.id) & (LemmaScript.script_id == LanguageScript.script_id),
            )
            .where(
                Lemma.id.in_(ids[start:start + _CHUNK]),
                or_(LanguageScript.is_pronunciation == True, LanguageScript.is_default == True),  # noqa: E712
            )
        ).all()
        for lemma_id, script_id, text, is_pronunciation in rows:
            if (text or "").strip():
                out.setdefault(int(lemma_id), []).append((0 if is_pronunciation else 1, int(script_id), text))
    return {
        lemma_id: [(sid, text) for _, sid, text in sorted(entries, key=lambda e: e[0])]
        for lemma_id, entries in out.items()
    }


def spoken_texts(
    session: Session,
    lemma_ids: Iterable[Any],
    order: Optional[Sequence[str]] = None,
    versions: Optional[dict[int, list[LemmaVersion]]] = None,
) -> dict[int, str]:
    """Lemma id -> the text to speak for a user with this text model ``order`` (None: newest).

    ``versions``: the lemmas' versions when the caller already loaded them."""
    from app.services.ai_model_service import admin_models, pick_version
    from app.services.lemma_service.versions import overlay, parse_content, versions_by_lemma

    ids = _ids(lemma_ids)
    if not ids:
        return {}
    if versions is None:
        versions = versions_by_lemma(session, ids)
    order = list(order) if order is not None else admin_models("text")
    out: dict[int, str] = {}
    for lemma_id, scripts in _spoken_script_texts(session, ids).items():
        shown: dict[str, Any] = {}
        lemma_versions = versions.get(lemma_id) or []
        picked = pick_version(lemma_versions, order)
        if picked is not None:
            canonical = {"scripts": {str(sid): text for sid, text in scripts}}
            shown = overlay(canonical, [parse_content(v) for v in lemma_versions], parse_content(picked)).get("scripts") or {}
        sid, text = scripts[0]
        out[lemma_id] = str(shown.get(str(sid), text)).strip()
    return out


def clips_for(session: Session, texts: dict[int, str]) -> dict[int, LemmaAudio]:
    """Lemma id -> the clip of its text in ``texts``, where one was made."""
    wanted = [(int(lemma_id), text_key(text)) for lemma_id, text in texts.items() if (text or "").strip()]
    out: dict[int, LemmaAudio] = {}
    for start in range(0, len(wanted), _CHUNK):
        rows = session.exec(
            select(LemmaAudio).where(
                tuple_(LemmaAudio.lemma_id, LemmaAudio.text_key).in_(wanted[start:start + _CHUNK])
            )
        ).all()
        out.update({row.lemma_id: row for row in rows})
    return out


def apply_audio(
    session: Session,
    responses: Iterable[Any],
    order: Optional[Sequence[str]] = None,
    versions: Optional[dict[int, list[LemmaVersion]]] = None,
) -> None:
    """Set, on lemma responses, ``audio_path`` to the clip of the text a user with this text
    model ``order`` is shown (None when it has none). Two queries per list."""
    targets = [r for r in responses if r is not None and getattr(r, "id", None) is not None]
    if not targets:
        return
    clips = clips_for(session, spoken_texts(session, [r.id for r in targets], order, versions))
    for response in targets:
        clip = clips.get(response.id)
        response.audio_path = clip_url(clip) if clip is not None else None


# --- Writing ---------------------------------------------------------------------------------


def write_audio_bytes(asset_path: str, data: bytes) -> None:
    """Save an MP3 at a served /assets/... path: to R2 when it is on (required), else the volume."""
    if object_storage_enabled():
        put_public_bytes(asset_path, data, AUDIO_CONTENT_TYPE)
        return
    try:
        path = _local_file(asset_path)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    except OSError as e:
        logger.error("Failed to save audio %s: %s", asset_path, e)
        raise InfrastructureError(f"Failed to save audio file: {e}") from e


def _remove_bytes(asset_path: str) -> None:
    try:
        if object_storage_enabled():
            delete_object(asset_path)
        else:
            _local_file(asset_path).unlink(missing_ok=True)
    except Exception as e:  # never block the row cleanup on storage errors
        logger.warning("Failed to delete audio %s: %s", asset_path, e)


def store_clip(session: Session, lemma_id: int, text: str, audio_bytes: bytes) -> LemmaAudio:
    """Save the clip of ``text`` of a lemma, replacing only that text's clip, and stamp
    ``lemma.audio_mtime``. Caller commits."""
    key = text_key(text)
    clip = session.get(LemmaAudio, (lemma_id, key))
    asset_path = clip.asset_path if clip is not None else clip_asset_path(lemma_id, key)
    write_audio_bytes(asset_path, audio_bytes)
    now = int(time.time())
    made = False
    if clip is None:
        try:
            with session.begin_nested():
                session.add(LemmaAudio(lemma_id=lemma_id, text_key=key, asset_path=asset_path, mtime=now))
            made = True
        except IntegrityError:  # another job made this text's clip meanwhile (same path)
            pass
        clip = session.get(LemmaAudio, (lemma_id, key))
    if not made:
        clip.mtime = max(now, clip.mtime + 1)  # a new ?v= even within the same second
        session.add(clip)
    lemma = session.get(Lemma, lemma_id)
    if lemma is not None:
        lemma.audio_mtime = max(clip.mtime, lemma.audio_mtime or 0)
        session.add(lemma)
    session.flush()
    return clip


def delete_clips(session: Session, lemma_ids: Iterable[Any]) -> None:
    """Remove every clip of these lemmas: files (best effort) and rows. Caller commits."""
    ids = _ids(lemma_ids)
    for start in range(0, len(ids), _CHUNK):
        chunk = ids[start:start + _CHUNK]
        paths = set(session.exec(select(LemmaAudio.asset_path).where(LemmaAudio.lemma_id.in_(chunk))).all())
        paths |= {legacy_asset_path(lemma_id) for lemma_id in chunk}
        for path in sorted(paths):
            _remove_bytes(path)
        if not object_storage_enabled():
            for lemma_id in chunk:
                try:
                    _local_file(f"/assets/audio/{lemma_id}").rmdir()
                except OSError:
                    pass
        session.exec(delete(LemmaAudio).where(LemmaAudio.lemma_id.in_(chunk)))


def delete_stale_clips(session: Session, lemma_ids: Optional[Iterable[Any]] = None) -> int:
    """Remove the clips of these lemmas (None: of every lemma with a clip) that say another text
    than the lemma now shows (the newest model's version over the canonical rows, as
    ``spoken_texts``): a lemma made again with another word keeps no clip of the old word, so
    it is made again from the new one when it is next played. Clips of the text shown stay.
    Files (best effort) and rows; ``lemma.audio_mtime`` follows. Returns how many went. Caller
    commits."""
    if lemma_ids is None:
        ids = sorted({int(i) for i in session.exec(select(LemmaAudio.lemma_id).distinct()).all()})
    else:
        ids = _ids(lemma_ids)
    removed = 0
    for start in range(0, len(ids), _CHUNK):
        chunk = ids[start:start + _CHUNK]
        shown = spoken_texts(session, chunk)
        clips = session.exec(select(LemmaAudio).where(LemmaAudio.lemma_id.in_(chunk))).all()
        touched: set[int] = set()
        for clip in clips:
            text = shown.get(clip.lemma_id)
            if not text or clip.text_key == text_key(text):
                continue  # no text to compare with (nothing is shown): leave it
            _remove_bytes(clip.asset_path)
            session.delete(clip)
            touched.add(clip.lemma_id)
            removed += 1
        if not touched:
            continue
        session.flush()
        left: dict[int, int] = {}
        for lemma_id, mtime in session.exec(
            select(LemmaAudio.lemma_id, LemmaAudio.mtime).where(LemmaAudio.lemma_id.in_(sorted(touched)))
        ).all():
            left[int(lemma_id)] = max(int(mtime), left.get(int(lemma_id), 0))
        for lemma in session.exec(select(Lemma).where(Lemma.id.in_(sorted(touched)))).all():
            lemma.audio_mtime = left.get(lemma.id)
            session.add(lemma)
        session.flush()
    return removed
