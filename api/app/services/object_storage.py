"""Talivo's media on the shared lfd-media store (Cloudflare R2, bucket talivo-media).

Empty credentials keep today's volume + /assets behavior. When configured,
puts are required for new media and the volume is not the source of truth.
Talivo keeps only its URL conventions here (/assets/... paths, MEDIA_PUBLIC_URL).
"""
from __future__ import annotations

import logging
from datetime import datetime
from typing import Iterator, Optional, Tuple
from urllib.parse import urlparse

from lfd_media import MediaConfig, MediaStore

from app.core.config import settings

logger = logging.getLogger(__name__)

_client: Optional[MediaStore] = None


def object_storage_enabled() -> bool:
    return bool(
        (settings.media_bucket or "").strip()
        and (settings.media_access_key_id or "").strip()
        and (settings.media_secret_access_key or "").strip()
    )


def boto3_importable() -> bool:
    """True when the R2 client library is installed (needed for local `railway run`)."""
    try:
        import boto3  # noqa: F401
    except ImportError:
        return False
    return True


def public_asset_url(asset_path: Optional[str], *, version: Optional[int] = None) -> Optional[str]:
    """Prefix a /assets/... path with MEDIA_PUBLIC_URL when set.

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
        origin = (settings.media_public_url or "").strip().rstrip("/")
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


def media_store() -> MediaStore:
    """The shared lfd-media store for the current settings (rebuilt when they change)."""
    global _client
    config = MediaConfig(
        bucket=settings.media_bucket.strip(),
        endpoint_url=(settings.media_endpoint_url or "").strip(),
        access_key_id=settings.media_access_key_id.strip(),
        secret_access_key=settings.media_secret_access_key.strip(),
        region=(settings.media_region or "auto").strip() or "auto",
        public_url=(settings.media_public_url or "").strip(),
    )
    if _client is None or _client.config != config:
        _client = MediaStore(config)
    return _client


def object_exists(asset_path: str) -> bool:
    if not object_storage_enabled():
        return False
    return media_store().exists(object_key_from_asset_path(asset_path))


def put_public_bytes(asset_path: str, data: bytes, content_type: Optional[str] = None) -> None:
    """Upload bytes. Raises on failure. No-op when storage is not configured."""
    if not object_storage_enabled():
        return
    media_store().put(object_key_from_asset_path(asset_path), data, content_type=content_type)


def get_object_bytes(asset_path: str) -> Optional[bytes]:
    if not object_storage_enabled():
        return None
    return media_store().get(object_key_from_asset_path(asset_path))


def delete_object(asset_path: str) -> bool:
    if not object_storage_enabled():
        return False
    return media_store().delete(object_key_from_asset_path(asset_path))


def iter_object_listings(prefix: str = "assets/") -> Iterator[Tuple[str, Optional[datetime]]]:
    """Yield (key, last_modified) for keys under prefix."""
    if not object_storage_enabled():
        return
    yield from media_store().list(prefix)


# Links from before the WebP backfill (scripts/convert_images_to_webp.py): shipped app builds and
# cached API responses may still ask for /assets/<id>.jpg. Report screenshots keep their format.
_LEGACY_IMAGE_SUFFIXES = (".jpg", ".jpeg", ".png")
_NOT_CONVERTED = ("report-screenshots/",)


def legacy_image_router(store: MediaStore, path: str = "/assets", key_prefix: str = "assets/"):
    """``GET {path}/<name>.jpg|.jpeg|.png``: a redirect to the converted ``<name>.webp`` when the
    store has it (on its public origin, else ``{path}/<name>.webp``), else the original as
    ``media_router`` serves it. Include it before ``media_router``."""
    from fastapi import APIRouter, HTTPException
    from fastapi.responses import RedirectResponse
    from lfd_media import Cache
    from lfd_media.fastapi import serve
    from lfd_media.optimize import webp_name

    router = APIRouter()

    def legacy(name: str):
        try:
            key = MediaStore.clean_key(key_prefix + name)
        except ValueError:
            raise HTTPException(status_code=404)
        if not name.startswith(_NOT_CONVERTED):
            webp = webp_name(key)
            if store.exists(webp):
                url = store.url(webp) or f"{path}/{webp.removeprefix(key_prefix)}"
                return RedirectResponse(url, status_code=302, headers={"Cache-Control": Cache.DAY})
        response = serve(store, key, cache=Cache.DAY)
        if response is None:
            raise HTTPException(status_code=404)
        return response

    for suffix in _LEGACY_IMAGE_SUFFIXES:
        def route(name: str, _suffix: str = suffix):
            return legacy(name + _suffix)

        router.add_api_route(f"{path}/{{name:path}}{suffix}", route, methods=["GET"], include_in_schema=False)
    return router
