"""S3-compatible object storage (Cloudflare R2) for public media.

Empty credentials keep today's volume + /assets behavior. When configured,
puts are required for new media and the volume is not the source of truth.
"""
from __future__ import annotations

import logging
from datetime import datetime
from typing import Iterator, Optional, Tuple
from urllib.parse import urlparse

from app.core.config import settings

logger = logging.getLogger(__name__)

# Long-lived CDN cache; `?v={mtime}` is the bust. Do not mark immutable —
# the R2 key is overwritten when a card image is replaced.
CACHE_CONTROL = "public, max-age=31536000"

_client = None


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
    lower = path.rsplit(".", 1)[-1].lower() if "." in path else ""
    return {
        "jpg": "image/jpeg",
        "jpeg": "image/jpeg",
        "png": "image/png",
        "webp": "image/webp",
        "gif": "image/gif",
        "mp3": "audio/mpeg",
        "wav": "audio/wav",
        "ogg": "audio/ogg",
    }.get(lower, "application/octet-stream")


def _s3_client():
    global _client
    if _client is not None:
        return _client
    import boto3
    from botocore.config import Config

    kwargs: dict = {
        "service_name": "s3",
        "aws_access_key_id": settings.aws_access_key_id.strip(),
        "aws_secret_access_key": settings.aws_secret_access_key.strip(),
        "region_name": (settings.aws_region or "auto").strip() or "auto",
        "config": Config(s3={"addressing_style": "path"}),
    }
    endpoint = (settings.aws_endpoint_url or "").strip()
    if endpoint:
        kwargs["endpoint_url"] = endpoint
    _client = boto3.client(**kwargs)
    return _client


def object_exists(asset_path: str) -> bool:
    if not object_storage_enabled():
        return False
    key = object_key_from_asset_path(asset_path)
    try:
        _s3_client().head_object(Bucket=settings.aws_s3_bucket.strip(), Key=key)
        return True
    except Exception:
        return False


def put_public_bytes(asset_path: str, data: bytes, content_type: Optional[str] = None) -> None:
    """Upload bytes. Raises on failure. No-op when storage is not configured."""
    if not object_storage_enabled():
        return
    key = object_key_from_asset_path(asset_path)
    ctype = content_type or content_type_for_path(asset_path)
    _s3_client().put_object(
        Bucket=settings.aws_s3_bucket.strip(),
        Key=key,
        Body=data,
        ContentType=ctype,
        CacheControl=CACHE_CONTROL,
    )
    logger.info("Uploaded %s to object storage (%s bytes)", key, len(data))


def get_object_bytes(asset_path: str) -> Optional[bytes]:
    if not object_storage_enabled():
        return None
    key = object_key_from_asset_path(asset_path)
    try:
        resp = _s3_client().get_object(Bucket=settings.aws_s3_bucket.strip(), Key=key)
        body = resp.get("Body")
        if body is None:
            return None
        return body.read()
    except Exception:
        return None


def delete_object(asset_path: str) -> bool:
    if not object_storage_enabled():
        return False
    key = object_key_from_asset_path(asset_path)
    try:
        _s3_client().delete_object(Bucket=settings.aws_s3_bucket.strip(), Key=key)
        return True
    except Exception:
        logger.warning("Object storage delete failed for %s", asset_path, exc_info=True)
        return False


def iter_object_listings(prefix: str = "assets/") -> Iterator[Tuple[str, Optional[datetime]]]:
    """Yield (key, last_modified) for keys under prefix."""
    if not object_storage_enabled():
        return
    client = _s3_client()
    bucket = settings.aws_s3_bucket.strip()
    token: Optional[str] = None
    while True:
        kwargs: dict = {"Bucket": bucket, "Prefix": prefix}
        if token:
            kwargs["ContinuationToken"] = token
        resp = client.list_objects_v2(**kwargs)
        for obj in resp.get("Contents") or []:
            key = obj.get("Key")
            if not key:
                continue
            yield str(key), obj.get("LastModified")
        if not resp.get("IsTruncated"):
            break
        token = resp.get("NextContinuationToken")
        if not token:
            break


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
