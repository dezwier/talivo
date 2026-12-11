"""Concept images keep one version per AI image model.

Each version is a ``concept_image`` row (concept, model, served asset path, mtime) and its WebP,
in R2 when object storage is on, else on the assets volume. Nothing is overwritten when a new
model makes an image: storing an image replaces only that model's version. A user sees the
version of their picked image model, else the next model down the admin's list
(``ai_model_service``); a version of a model left off the admin's list is hidden.

- Paths: the images stored before versions exist keep ``/assets/{id}.webp`` (model
  gpt-5-mini, migration 188); a new model's version goes to ``/assets/{id}/{model}.webp``.
  A model's version keeps its path when it is replaced (the ?v= mtime changes).
- Generated images (worker, admin regenerate, image_prefill) are stored as the version of the
  model that made them.
- Uploads (``POST /concept-image/upload``) are the image the app shows for the card: an AI
  preview the user accepted (made by the current image model) or a photo of their own. The
  server cannot tell the two apart, so an upload is stored as the current image model's
  version. A user who pinned an older model keeps seeing that model's version.
- ``concept.image_mtime`` stays the denormalized "has an image" / default cache-buster: the
  mtime of the version the admin's list shows first (any version's when none is on the list),
  null when there is none. It is recomputed whenever versions change.
- Deleting a concept's image (or the concept) removes every version: rows and files.
"""
from __future__ import annotations

import logging
import re
import time
from contextlib import contextmanager
from pathlib import Path
from typing import Iterable, Iterator, Optional, Sequence

from sqlmodel import Session, select

from app.core.database import engine
from app.core.exceptions import InfrastructureError
from app.models.models import Concept, ConceptImage
from app.services.ai_model_service import admin_models, pick_version
from app.services.object_storage import (
    delete_object,
    object_storage_enabled,
    public_asset_url,
    put_public_bytes,
)
from app.utils.assets_utils import ensure_concept_assets_directory

logger = logging.getLogger(__name__)

IMAGE_SUFFIX = ".webp"
IMAGE_CONTENT_TYPE = "image/webp"
_UNSAFE = re.compile(r"[^A-Za-z0-9._-]+")


@contextmanager
def _session_scope(session: Optional[Session]) -> Iterator[Session]:
    if session is not None:
        yield session
        return
    with Session(engine) as own:
        yield own


def legacy_asset_path(concept_id: int) -> str:
    """Where the image stored before versions lives (model gpt-5-mini)."""
    return f"/assets/{concept_id}{IMAGE_SUFFIX}"


def model_path_segment(model: str) -> str:
    """A model name as a safe file name (no slashes, dots-only or empty names)."""
    segment = _UNSAFE.sub("-", (model or "").strip()).strip(".-")
    return segment or "model"


def version_asset_path(concept_id: int, model: str) -> str:
    """Where a new model's version of a concept image is stored."""
    return f"/assets/{concept_id}/{model_path_segment(model)}{IMAGE_SUFFIX}"


def local_asset_file(asset_path: str) -> Path:
    """The file of an /assets/... path on the assets volume (only when R2 is off)."""
    return ensure_concept_assets_directory() / asset_path.removeprefix("/assets/").lstrip("/")


def version_url(version: ConceptImage) -> Optional[str]:
    return public_asset_url(version.asset_path, version=version.mtime)


# --- Reading ---------------------------------------------------------------------------------


def versions_by_concept(session: Session, concept_ids: Iterable[int]) -> dict[int, list[ConceptImage]]:
    ids = sorted({int(cid) for cid in concept_ids if cid is not None})
    out: dict[int, list[ConceptImage]] = {}
    for start in range(0, len(ids), 1000):
        rows = session.exec(
            select(ConceptImage).where(ConceptImage.concept_id.in_(ids[start:start + 1000]))
        ).all()
        for row in rows:
            out.setdefault(row.concept_id, []).append(row)
    return out


def chosen_versions(
    session: Session, concept_ids: Iterable[int], order: Optional[Sequence[str]] = None
) -> dict[int, ConceptImage]:
    """Per concept, the version a user with this model ``order`` sees (default: newest)."""
    order = list(order) if order is not None else admin_models("image")
    out: dict[int, ConceptImage] = {}
    for concept_id, versions in versions_by_concept(session, concept_ids).items():
        picked = pick_version(versions, order)
        if picked is not None:
            out[concept_id] = picked
    return out


def concept_image_urls(
    session: Session, concept_ids: Iterable[int], order: Optional[Sequence[str]] = None
) -> dict[int, str]:
    """Concept id -> public image URL of the version this model ``order`` shows; one query."""
    out: dict[int, str] = {}
    for concept_id, version in chosen_versions(session, concept_ids, order).items():
        url = version_url(version)
        if url:
            out[concept_id] = url
    return out


def concept_image_asset_paths(
    session: Session, concept_ids: Iterable[int], order: Optional[Sequence[str]] = None
) -> dict[int, str]:
    """Concept id -> /assets/... path of the version this model ``order`` shows."""
    return {cid: v.asset_path for cid, v in chosen_versions(session, concept_ids, order).items()}


def concept_image_url(
    concept_id: int, *, order: Optional[Sequence[str]] = None, session: Optional[Session] = None
) -> Optional[str]:
    with _session_scope(session) as sess:
        return concept_image_urls(sess, [concept_id], order).get(concept_id)


def get_version(session: Session, concept_id: int, model: str) -> Optional[ConceptImage]:
    return session.get(ConceptImage, (concept_id, model))


def expected_asset_path(session: Session, concept_id: int, model: str) -> str:
    """The path of this model's version: where it is, else where a new one goes."""
    existing = get_version(session, concept_id, model)
    return existing.asset_path if existing is not None else version_asset_path(concept_id, model)


def has_version(concept_id: int, model: str, session: Optional[Session] = None) -> bool:
    with _session_scope(session) as sess:
        return get_version(sess, concept_id, model) is not None


def concept_ids_with_version(concept_ids: Iterable[int], model: str) -> set[int]:
    ids = list({int(cid) for cid in concept_ids})
    if not ids:
        return set()
    with Session(engine) as session:
        rows = session.exec(
            select(ConceptImage.concept_id).where(
                ConceptImage.model == model, ConceptImage.concept_id.in_(ids)
            )
        ).all()
    return {int(r) for r in rows}


def concept_ids_with_any_version() -> set[int]:
    with Session(engine) as session:
        rows = session.exec(select(ConceptImage.concept_id).distinct()).all()
    return {int(r) for r in rows}


# --- Writing ---------------------------------------------------------------------------------


def _write_bytes(asset_path: str, image_bytes: bytes) -> Path:
    if object_storage_enabled():
        put_public_bytes(asset_path, image_bytes, IMAGE_CONTENT_TYPE)
        return Path(asset_path.removeprefix("/assets/"))
    try:
        path = local_asset_file(asset_path)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(image_bytes)
    except OSError as e:
        logger.error("Failed to save image %s: %s", asset_path, e)
        raise InfrastructureError(f"Failed to save image: {e}") from e
    logger.info("Saved image to %s", path)
    return path


def _remove_bytes(asset_path: str) -> bool:
    if object_storage_enabled():
        return bool(delete_object(asset_path))
    path = local_asset_file(asset_path)
    if not path.exists():
        return False
    try:
        path.unlink()
        return True
    except OSError as e:
        logger.warning("Failed to delete image file %s: %s", path, e)
        return False


def refresh_image_mtime(session: Session, concept_id: int) -> Optional[int]:
    """Set concept.image_mtime from its versions (see the module docstring); not committed."""
    concept = session.get(Concept, concept_id)
    if concept is None:
        return None
    versions = list(
        session.exec(select(ConceptImage).where(ConceptImage.concept_id == concept_id)).all()
    )
    picked = pick_version(versions, admin_models("image"))
    if picked is None and versions:
        picked = max(versions, key=lambda v: v.mtime)
    concept.image_mtime = picked.mtime if picked is not None else None
    session.add(concept)
    return concept.image_mtime


def store_version(
    concept_id: int, model: str, image_bytes: bytes, session: Optional[Session] = None
) -> Path:
    """Save ``model``'s version of a concept image (WebP bytes), replacing only that version.

    Commits: FastAPI's get_session() rolls back on exit, and a lost stamp would keep serving
    the old ?v= URL.
    """
    with _session_scope(session) as sess:
        asset_path = expected_asset_path(sess, concept_id, model)
        written = _write_bytes(asset_path, image_bytes)
        if sess.get(Concept, concept_id) is None:
            logger.warning("Concept %s is gone; stored its image without a version row", concept_id)
            return written
        version = get_version(sess, concept_id, model)
        now = int(time.time())
        if version is None:
            version = ConceptImage(concept_id=concept_id, model=model, asset_path=asset_path, mtime=now)
        else:
            version.mtime = max(now, version.mtime + 1)  # a new ?v= even within the same second
        sess.add(version)
        sess.flush()
        refresh_image_mtime(sess, concept_id)
        sess.commit()
        return written


def delete_versions(concept_id: int, session: Optional[Session] = None, *, commit: bool = True) -> bool:
    """Remove every version of a concept's image (files best-effort) and clear image_mtime."""
    with _session_scope(session) as sess:
        versions = list(
            sess.exec(select(ConceptImage).where(ConceptImage.concept_id == concept_id)).all()
        )
        paths = {v.asset_path for v in versions} | {legacy_asset_path(concept_id)}
        if object_storage_enabled():
            paths.add(f"/assets/{concept_id}.jpg")  # a JPEG from before the WebP backfill
        deleted = False
        for path in sorted(paths):
            try:
                deleted = _remove_bytes(path) or deleted
            except Exception as e:  # never block the row cleanup on storage errors
                logger.warning("Failed to delete concept image %s: %s", path, e)
        if not object_storage_enabled():
            try:
                local_asset_file(f"/assets/{concept_id}").rmdir()
            except OSError:
                pass
        for version in versions:
            sess.delete(version)
        concept = sess.get(Concept, concept_id)
        if concept is not None and concept.image_mtime is not None:
            concept.image_mtime = None
            sess.add(concept)
        if commit:
            sess.commit()
        else:
            sess.flush()
        return deleted or bool(versions)
