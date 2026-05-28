"""Storage and log-capture primitives for admin cron runs."""

from __future__ import annotations

import json
import threading
from datetime import datetime, timezone
from typing import Any, Callable, Optional

from sqlalchemy import desc, select
from sqlmodel import Session

from app.models.admin_cron_run import AdminCronRun, AdminCronRunLog

ACTIVE_STATUSES = frozenset({"pending", "running"})
RUN_TTL_SECONDS = 7 * 24 * 3600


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


class _DbRunStore(_RunStore):
    def __init__(self, db_engine) -> None:
        self._lock = threading.Lock()
        self._engine = db_engine

    def _with_session(self) -> Session:
        return Session(self._engine)

    def create_run(self, run: dict[str, Any]) -> None:
        with self._lock, self._with_session() as session:
            session.add(AdminCronRun(**run))
            session.commit()

    def update_run(self, run_id: str, **fields: Any) -> None:
        with self._lock, self._with_session() as session:
            row = session.get(AdminCronRun, run_id)
            if row is None:
                return
            for key, value in fields.items():
                setattr(row, key, value)
            session.add(row)
            session.commit()

    def get_run(self, run_id: str) -> Optional[dict[str, Any]]:
        with self._with_session() as session:
            row = session.get(AdminCronRun, run_id)
            return None if row is None else _run_row_to_dict(row)

    def list_runs(self, *, limit: int) -> list[dict[str, Any]]:
        with self._with_session() as session:
            rows = session.scalars(
                select(AdminCronRun).order_by(desc(AdminCronRun.started_at)).limit(limit)
            ).all()
            return [_run_row_to_dict(row) for row in rows]

    def append_log(self, run_id: str, line: str) -> None:
        with self._lock, self._with_session() as session:
            session.add(
                AdminCronRunLog(
                    run_id=run_id,
                    line=line,
                    created_at=datetime.now(timezone.utc),
                )
            )
            session.commit()

    def get_logs(self, run_id: str, cursor: int) -> tuple[list[str], int]:
        with self._with_session() as session:
            rows = session.scalars(
                select(AdminCronRunLog)
                .where(AdminCronRunLog.run_id == run_id, AdminCronRunLog.id > cursor)
                .order_by(AdminCronRunLog.id)
            ).all()
            lines = [row.line for row in rows]
            next_cursor = rows[-1].id if rows and rows[-1].id is not None else cursor
            return lines, int(next_cursor)

    def request_cancel(self, run_id: str) -> None:
        self.update_run(run_id, cancel_requested=True)

    def is_cancel_requested(self, run_id: str) -> bool:
        with self._with_session() as session:
            row = session.get(AdminCronRun, run_id)
            return bool(row and row.cancel_requested)

    def get_active_run_id(self, job_type: str) -> Optional[str]:
        with self._with_session() as session:
            row = session.scalars(
                select(AdminCronRun)
                .where(
                    AdminCronRun.job_type == job_type,
                    AdminCronRun.status.in_(sorted(ACTIVE_STATUSES)),
                )
                .order_by(desc(AdminCronRun.started_at))
            ).first()
            return None if row is None else row.id

    def set_active_run(self, job_type: str, run_id: str) -> None:
        return

    def clear_active_run(self, job_type: str, run_id: str) -> None:
        return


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
        runs.sort(key=lambda row: row.get("started_at") or "", reverse=True)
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


def _run_row_to_dict(row: AdminCronRun) -> dict[str, Any]:
    stats = json.loads(row.stats_json) if row.stats_json else None
    filters = json.loads(row.filters_json) if row.filters_json else None
    return {
        "id": row.id,
        "job_type": row.job_type,
        "status": row.status,
        "max_items": row.max_items,
        "matched_concept_count": row.matched_concept_count,
        "admin_user_id": row.admin_user_id,
        "exit_code": row.exit_code,
        "stats": stats,
        "filters": filters,
        "cancel_requested": row.cancel_requested,
        "started_at": row.started_at,
        "finished_at": row.finished_at,
    }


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
