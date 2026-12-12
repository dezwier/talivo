"""Where export PDFs live: the media bucket (R2) under ``exports/``, never on a volume.

Keys are ``exports/flashcards/{user_id}/{export_id}.pdf``; the export id is a random uuid4.
Phones download through a short-lived signed URL. Without bucket credentials (local runs,
pytest) the files go to a folder next to ASSETS_PATH and the API serves the bytes itself.
"""
from __future__ import annotations

import os
import tempfile
from datetime import datetime
from typing import Iterator, Optional, Tuple

from lfd_media import MediaConfig, MediaStore

from app.core.config import settings
from app.services.object_storage import media_store, object_storage_enabled

PDF_CONTENT_TYPE = "application/pdf"
# Not cached by the CDN or the phone: the file is personal and is deleted when it expires.
_CACHE_CONTROL = "private, no-store"
SIGNED_URL_SECONDS = 3600


def _store() -> MediaStore:
    if object_storage_enabled():
        return media_store()
    root = settings.assets_path or tempfile.gettempdir()
    return MediaStore(MediaConfig(local_dir=os.path.join(root, "flashcard-exports")))


PREFIX = "exports/flashcards/"


def export_key(user_id: int, export_id: str) -> str:
    return f"{PREFIX}{int(user_id)}/{export_id}.pdf"


def put_pdf(key: str, data: bytes) -> None:
    """Store the PDF. Raises on failure."""
    _store().put(key, data, content_type=PDF_CONTENT_TYPE, cache_control=_CACHE_CONTROL)


def signed_url(key: str) -> Optional[str]:
    """A temporary download link; None without a bucket (use ``read_pdf``)."""
    return _store().signed_url(key, expires_in=SIGNED_URL_SECONDS)


def read_pdf(key: str) -> Optional[bytes]:
    return _store().get(key)


def delete_pdf(key: str) -> bool:
    return _store().delete(key)


def list_pdfs() -> Iterator[Tuple[str, Optional[datetime]]]:
    """(key, last modified) of every export file, to find ones no row points to."""
    return _store().list(PREFIX)
