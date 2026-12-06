"""In-process cache for platform config (app_setting overrides), refreshed every minute.

The process that saves a setting drops its cache at once; other processes (the worker, cron)
see the change within `_CACHE_TTL_SECONDS`.
"""
from __future__ import annotations

import threading
import time
from dataclasses import dataclass
from typing import Any, Optional

_CACHE_TTL_SECONDS = 60.0


@dataclass
class _CacheSnapshot:
    overrides: dict[str, Any]
    loaded_at: float


_lock = threading.Lock()
_snapshot: Optional[_CacheSnapshot] = None


def get_cached_snapshot() -> Optional[_CacheSnapshot]:
    with _lock:
        return _snapshot


def set_cached_snapshot(overrides: dict[str, Any]) -> None:
    global _snapshot
    with _lock:
        _snapshot = _CacheSnapshot(overrides=dict(overrides), loaded_at=time.monotonic())


def snapshot_is_stale(snapshot: _CacheSnapshot) -> bool:
    return time.monotonic() - snapshot.loaded_at > _CACHE_TTL_SECONDS


def reset_cache_for_tests() -> None:
    global _snapshot
    with _lock:
        _snapshot = None
