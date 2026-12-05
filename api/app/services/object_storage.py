"""Talivo's media on the shared lfd-media store (Cloudflare R2, bucket talivo-media).

Empty credentials keep today's volume + /assets behavior. When configured,
puts are required for new media and the volume is not the source of truth.
Talivo keeps only its URL conventions here (/assets/... paths, ASSETS_BASE_URL).
"""
from __future__ import annotations

import logging
from datetime import datetime
from typing import Iterator, Optional, Tuple
from urllib.parse import urlparse

from lfd_media import MediaConfig, MediaStore, content_type_for

from app.core.config import settings

logger = logging.getLogger(__name__)

_client: Optional[MediaStore] = None


def object_storage_enabled() -> bool:
    return bool(
        (settings.aws_s3_bucket or "").strip()
        and (settings.aws_access_key_id or "").strip()
        and (settings.aws_secret_access_key or "").strip()
    )


def boto3_importable() -> bool:
    """True when the R2 client library is installed (needed for local `railway run`)."""
    try:
        import boto3  # noqa: F401
    except ImportError:
        return False
    return True


def reset_client_for_tests() -> None:
    global _client
    _client = None


def public_asset_url(asset_path: Optional[str], *, version: Optional[int] = None) -> Optional[str]:
    """Prefix a /assets/... path with ASSETS_BASE_URL when set.

    Absolute http(s) URLs keep their origin; only the path is reused for versioning.
    """
    if not asset_path:
        return asset_path
    raw = asset_path.strip()
    if raw.startswith("http://") or raw.startswith("https://"):
        parsed = urlparse(raw)
        url = f"{parsed.scheme}://{parsed.netloc}{parsed.path}"
    elif raw.startswith("/assets/"):
        path = raw.split("?", 1)[0]
        origin = (settings.assets_base_url or "").strip().rstrip("/")
        url = f"{origin}{path}" if origin else path
    else:
        return raw
    if version is not None:
        url = f"{url}?v={version}"
    return url


def asset_path_from_url(url: str) -> Optional[str]:
    """Return /assets/... without query string, or None if not an assets URL."""
    if not url:
        return None
    raw = url.strip()
    if raw.startswith("http://") or raw.startswith("https://"):
        raw = urlparse(raw).path
    path = raw.split("?", 1)[0]
    if not path.startswith("/assets/"):
        return None
    return path


def object_key_from_asset_path(asset_path: str) -> str:
    path = asset_path_from_url(asset_path) or asset_path
    return path.lstrip("/")


def content_type_for_path(path: str) -> str:
    return content_type_for(path)


def _store() -> MediaStore:
    """The shared lfd-media store for the current settings (rebuilt when they change)."""
    global _client
    config = MediaConfig(
        bucket=settings.aws_s3_bucket.strip(),
        endpoint_url=(settings.aws_endpoint_url or "").strip(),
        access_key_id=settings.aws_access_key_id.strip(),
        secret_access_key=settings.aws_secret_access_key.strip(),
        region=(settings.aws_region or "auto").strip() or "auto",
        public_url=(settings.assets_base_url or "").strip(),
    )
    if _client is None or _client.config != config:
        _client = MediaStore(config)
    return _client


def object_exists(asset_path: str) -> bool:
    if not object_storage_enabled():
        return False
    return _store().exists(object_key_from_asset_path(asset_path))


def put_public_bytes(asset_path: str, data: bytes, content_type: Optional[str] = None) -> None:
    """Upload bytes. Raises on failure. No-op when storage is not configured."""
    if not object_storage_enabled():
        return
    _store().put(object_key_from_asset_path(asset_path), data, content_type=content_type)


def get_object_bytes(asset_path: str) -> Optional[bytes]:
    if not object_storage_enabled():
        return None
    return _store().get(object_key_from_asset_path(asset_path))


def delete_object(asset_path: str) -> bool:
    if not object_storage_enabled():
        return False
    return _store().delete(object_key_from_asset_path(asset_path))


def iter_object_listings(prefix: str = "assets/") -> Iterator[Tuple[str, Optional[datetime]]]:
    """Yield (key, last_modified) for keys under prefix."""
    if not object_storage_enabled():
        return
    yield from _store().list(prefix)


def mirror_asset_best_effort(
    asset_path: str,
    data: bytes,
    content_type: Optional[str] = None,
) -> bool:
    """Upload when R2 is configured. Log and return False on failure."""
    if not object_storage_enabled():
        return False
    try:
        put_public_bytes(asset_path, data, content_type)
        return True
    except Exception:
        logger.warning(
            "Object storage upload failed for %s; local /assets fallback still applies",
            asset_path,
            exc_info=True,
        )
        return False
