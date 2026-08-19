"""In-process cache and optional Redis version for platform config."""
from __future__ import annotations

import logging
import threading
import time
from dataclasses import dataclass
from typing import Any, Optional

from app.core.config import settings

_logger = logging.getLogger(__name__)

REDIS_VERSION_KEY = "platform_config:version"
_CACHE_TTL_SECONDS = 60.0


@dataclass
class _CacheSnapshot:
    overrides: dict[str, Any]
    loaded_at: float
    redis_version: Optional[str]


_lock = threading.Lock()
_snapshot: Optional[_CacheSnapshot] = None
_redis_disabled_reason: Optional[str] = None


def _redis_client():
    global _redis_disabled_reason
    if _redis_disabled_reason:
        return None
    if not settings.redis_url:
        return None
    try:
        import redis

        return redis.from_url(settings.redis_url, decode_responses=True)
    except Exception as exc:  # pragma: no cover - defensive
        _redis_disabled_reason = str(exc)
        _logger.warning(
            "Redis unavailable for platform_config cache (disabled for this process): %s",
            exc,
        )
        return None


def get_redis_version() -> Optional[str]:
    global _redis_disabled_reason
    client = _redis_client()
    if client is None:
        return None
    try:
        return client.get(REDIS_VERSION_KEY)
    except Exception as exc:  # pragma: no cover
        _redis_disabled_reason = str(exc)
        _logger.warning(
            "Failed to read platform_config version from Redis "
            "(disabled for this process): %s",
            exc,
        )
        return None


def bump_redis_version() -> None:
    client = _redis_client()
    if client is None:
        return
    try:
        client.incr(REDIS_VERSION_KEY)
    except Exception:
        try:
            client.set(REDIS_VERSION_KEY, "1")
        except Exception as exc:  # pragma: no cover
            _logger.warning("Failed to bump platform_config version in Redis: %s", exc)


def get_cached_snapshot() -> Optional[_CacheSnapshot]:
    with _lock:
        return _snapshot


def set_cached_snapshot(overrides: dict[str, Any], redis_version: Optional[str]) -> None:
    global _snapshot
    with _lock:
        _snapshot = _CacheSnapshot(
            overrides=dict(overrides),
            loaded_at=time.monotonic(),
            redis_version=redis_version,
        )


def snapshot_is_stale(snapshot: _CacheSnapshot) -> bool:
    if time.monotonic() - snapshot.loaded_at > _CACHE_TTL_SECONDS:
        return True
    current_version = get_redis_version()
    if current_version is None:
        return False
    return snapshot.redis_version != current_version


def reset_cache_for_tests() -> None:
    global _snapshot, _redis_disabled_reason
    with _lock:
        _snapshot = None
        _redis_disabled_reason = None
