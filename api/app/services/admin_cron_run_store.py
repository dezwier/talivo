"""Storage and log-capture primitives for admin cron runs.

Production uses Redis. Local/tests without REDIS_URL use in-process memory.
Run metadata is not stored in Postgres.
"""

from __future__ import annotations

import json
import threading
from datetime import datetime, timezone
from typing import Any, Callable, Optional

ACTIVE_STATUSES = frozenset({"pending", "running"})
RUN_TTL_SECONDS = 7 * 24 * 3600
_SORT_EPOCH = datetime.min.replace(tzinfo=timezone.utc)


class _LogCapture:
    """Capture stdout/stderr lines into the run log store; optionally mirror to a stream."""

    def __init__(self, append_fn: Callable[[str], None], mirror: Any | None = None):
        self._append = append_fn
        self._mirror = mirror
        self._buf = ""

    def write(self, text: str) -> int:
        if not text:
            return 0
        if self._mirror is not None:
            self._mirror.write(text)
            self._mirror.flush()
        self._buf += text
        while "\n" in self._buf:
            line, self._buf = self._buf.split("\n", 1)
            if line:
                self._append(line)
        return len(text)

    def flush(self) -> None:
        if self._mirror is not None:
            self._mirror.flush()
        if self._buf:
            self._append(self._buf)
            self._buf = ""


class _StdoutTee(_LogCapture):
    """Back-compat alias for tests: always mirror to sys.stdout."""

    def __init__(self, append_fn: Callable[[str], None], underlying: Any):
        super().__init__(append_fn, mirror=underlying)


class _RunStore:
    def create_run(self, run: dict[str, Any]) -> None:
        raise NotImplementedError

    def update_run(self, run_id: str, **fields: Any) -> None:
        raise NotImplementedError

    def get_run(self, run_id: str) -> Optional[dict[str, Any]]:
        raise NotImplementedError

    def list_runs(self, *, limit: int) -> list[dict[str, Any]]:
        raise NotImplementedError

    def append_log(self, run_id: str, line: str) -> None:
        raise NotImplementedError

    def get_logs(self, run_id: str, cursor: int) -> tuple[list[str], int]:
        raise NotImplementedError

    def request_cancel(self, run_id: str) -> None:
        raise NotImplementedError

    def is_cancel_requested(self, run_id: str) -> bool:
        raise NotImplementedError

    def get_active_run_id(self, job_type: str) -> Optional[str]:
        raise NotImplementedError

    def set_active_run(self, job_type: str, run_id: str) -> None:
        raise NotImplementedError

    def clear_active_run(self, job_type: str, run_id: str) -> None:
        raise NotImplementedError


class _MemoryRunStore(_RunStore):
    """In-process store for local/dev and tests when Redis is not configured."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._runs: dict[str, dict[str, Any]] = {}
        self._logs: dict[str, list[str]] = {}
        self._cancel: set[str] = set()
        self._active: dict[str, str] = {}

    def create_run(self, run: dict[str, Any]) -> None:
        run_id = str(run["id"])
        with self._lock:
            self._runs[run_id] = dict(run)
            self._logs.setdefault(run_id, [])

    def update_run(self, run_id: str, **fields: Any) -> None:
        with self._lock:
            row = self._runs.get(run_id)
            if row is None:
                return
            row.update(fields)

    def get_run(self, run_id: str) -> Optional[dict[str, Any]]:
        with self._lock:
            row = self._runs.get(run_id)
            return None if row is None else _normalize_run_dict(dict(row))

    def list_runs(self, *, limit: int) -> list[dict[str, Any]]:
        with self._lock:
            runs = [_normalize_run_dict(dict(row)) for row in self._runs.values()]
        runs.sort(key=lambda row: row.get("started_at") or _SORT_EPOCH, reverse=True)
        return runs[:limit]

    def append_log(self, run_id: str, line: str) -> None:
        with self._lock:
            self._logs.setdefault(run_id, []).append(line)

    def get_logs(self, run_id: str, cursor: int) -> tuple[list[str], int]:
        with self._lock:
            lines = self._logs.get(run_id, [])
            sliced = list(lines[cursor:])
        return sliced, cursor + len(sliced)

    def request_cancel(self, run_id: str) -> None:
        with self._lock:
            self._cancel.add(run_id)
        self.update_run(run_id, cancel_requested=True)

    def is_cancel_requested(self, run_id: str) -> bool:
        with self._lock:
            return run_id in self._cancel

    def get_active_run_id(self, job_type: str) -> Optional[str]:
        with self._lock:
            return self._active.get(job_type)

    def set_active_run(self, job_type: str, run_id: str) -> None:
        with self._lock:
            self._active[job_type] = run_id

    def clear_active_run(self, job_type: str, run_id: str) -> None:
        with self._lock:
            if self._active.get(job_type) == run_id:
                self._active.pop(job_type, None)


class _RedisRunStore(_RunStore):
    def __init__(self, redis_url: str) -> None:
        from redis import Redis

        self._redis = Redis.from_url(redis_url, decode_responses=True)
        self._lock = threading.Lock()

    def _meta_key(self, run_id: str) -> str:
        return f"admin_cron_run:{run_id}"

    def _logs_key(self, run_id: str) -> str:
        return f"admin_cron_run:{run_id}:logs"

    def _cancel_key(self, run_id: str) -> str:
        return f"admin_cron_run:{run_id}:cancel"

    def _active_key(self, job_type: str) -> str:
        return f"admin_cron_run:active:{job_type}"

    def create_run(self, run: dict[str, Any]) -> None:
        run_id = str(run["id"])
        payload = dict(run)
        for key in ("started_at", "finished_at"):
            value = payload.get(key)
            if isinstance(value, datetime):
                payload[key] = value.isoformat()
        with self._lock:
            self._redis.set(self._meta_key(run_id), json.dumps(payload), ex=RUN_TTL_SECONDS)

    def update_run(self, run_id: str, **fields: Any) -> None:
        with self._lock:
            raw = self._redis.get(self._meta_key(run_id))
            if raw is None:
                return
            payload = json.loads(raw)
            for key, value in fields.items():
                if isinstance(value, datetime):
                    value = value.isoformat()
                payload[key] = value
            self._redis.set(self._meta_key(run_id), json.dumps(payload), ex=RUN_TTL_SECONDS)

    def get_run(self, run_id: str) -> Optional[dict[str, Any]]:
        raw = self._redis.get(self._meta_key(run_id))
        if raw is None:
            return None
        payload = json.loads(raw)
        return _normalize_run_dict(payload)

    def list_runs(self, *, limit: int) -> list[dict[str, Any]]:
        keys = self._redis.keys("admin_cron_run:*")
        meta_keys = [
            key
            for key in keys
            if key.count(":") == 1 and not key.endswith(":logs") and ":active:" not in key
        ]
        runs: list[dict[str, Any]] = []
        for key in meta_keys:
            raw = self._redis.get(key)
            if raw is None:
                continue
            runs.append(_normalize_run_dict(json.loads(raw)))
        runs.sort(key=lambda row: row.get("started_at") or _SORT_EPOCH, reverse=True)
        return runs[:limit]

    def append_log(self, run_id: str, line: str) -> None:
        key = self._logs_key(run_id)
        with self._lock:
            self._redis.rpush(key, line)
            self._redis.expire(key, RUN_TTL_SECONDS)

    def get_logs(self, run_id: str, cursor: int) -> tuple[list[str], int]:
        lines = self._redis.lrange(self._logs_key(run_id), cursor, -1)
        next_cursor = cursor + len(lines)
        return lines, next_cursor

    def request_cancel(self, run_id: str) -> None:
        with self._lock:
            self._redis.set(self._cancel_key(run_id), "1", ex=RUN_TTL_SECONDS)
        self.update_run(run_id, cancel_requested=True)

    def is_cancel_requested(self, run_id: str) -> bool:
        return self._redis.get(self._cancel_key(run_id)) == "1"

    def get_active_run_id(self, job_type: str) -> Optional[str]:
        return self._redis.get(self._active_key(job_type))

    def set_active_run(self, job_type: str, run_id: str) -> None:
        self._redis.set(self._active_key(job_type), run_id, ex=RUN_TTL_SECONDS)

    def clear_active_run(self, job_type: str, run_id: str) -> None:
        current = self._redis.get(self._active_key(job_type))
        if current == run_id:
            self._redis.delete(self._active_key(job_type))


def _normalize_run_dict(payload: dict[str, Any]) -> dict[str, Any]:
    out = dict(payload)
    for key in ("started_at", "finished_at"):
        value = out.get(key)
        if isinstance(value, str) and value:
            out[key] = datetime.fromisoformat(value)
    if "stats" not in out and out.get("stats_json"):
        out["stats"] = json.loads(out["stats_json"])
    if "filters" not in out and out.get("filters_json"):
        out["filters"] = json.loads(out["filters_json"])
    return out
