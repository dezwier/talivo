"""Process-local request counters and hot-path latency for cheap ops visibility.

Reset on process restart. Not a substitute for Prometheus.
"""
from __future__ import annotations

from collections import defaultdict, deque
from threading import Lock
from typing import Optional

_lock = Lock()
_json_n = 0
_assets_n = 0

HOT_PATH_PREFIXES = (
    "/api/v1/dictionary",
    "/api/v1/lessons/complete",
    "/api/v1/lessons/generate",
)
_HOT_WINDOW = 200
_hot_samples: dict[str, deque[int]] = defaultdict(lambda: deque(maxlen=_HOT_WINDOW))


def hot_path_key(path: str) -> Optional[str]:
    for prefix in HOT_PATH_PREFIXES:
        if path.startswith(prefix):
            return prefix
    return None


def record_request(kind: str) -> None:
    global _json_n, _assets_n
    with _lock:
        if kind == "assets":
            _assets_n += 1
        else:
            _json_n += 1


def record_hot_path(path: str, duration_ms: int) -> None:
    key = hot_path_key(path)
    if key is None:
        return
    with _lock:
        _hot_samples[key].append(duration_ms)


def snapshot() -> dict[str, int]:
    with _lock:
        return {"json_n": _json_n, "assets_n": _assets_n}


def _percentile(sorted_vals: list[int], p: float) -> int:
    idx = int(round((p / 100.0) * (len(sorted_vals) - 1)))
    return sorted_vals[max(0, min(len(sorted_vals) - 1, idx))]


def hot_path_snapshot() -> dict[str, dict[str, Optional[int]]]:
    with _lock:
        copied = {key: list(samples) for key, samples in _hot_samples.items()}
    out: dict[str, dict[str, Optional[int]]] = {}
    for prefix in HOT_PATH_PREFIXES:
        vals = sorted(copied.get(prefix, []))
        if not vals:
            out[prefix] = {"n": 0, "p50_ms": None, "p95_ms": None, "max_ms": None}
            continue
        out[prefix] = {
            "n": len(vals),
            "p50_ms": _percentile(vals, 50),
            "p95_ms": _percentile(vals, 95),
            "max_ms": vals[-1],
        }
    return out


def reset_for_tests() -> None:
    global _json_n, _assets_n
    with _lock:
        _json_n = 0
        _assets_n = 0
        _hot_samples.clear()
