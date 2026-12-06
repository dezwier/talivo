"""Storage and log-capture primitives for admin cron runs.

Runs and their log lines live in Postgres (`admin_cron_run`, `admin_cron_run_log`), kept 7 days,
so the API and the admin worker see the same run. Tests may swap in the in-memory store.
"""

from __future__ import annotations

import json
import threading
from datetime import datetime, timedelta, timezone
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
    """In-process store for tests (reset_admin_cron_run_store_for_tests)."""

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


class _SqlRunStore(_RunStore):
    """Runs in `admin_cron_run` (columns for what is queried, the rest in `data`), log lines in
    `admin_cron_run_log`. The active run of a job type is the newest run still pending or running."""

    _COLUMNS = ("job_type", "status", "started_at", "finished_at", "cancel_requested")

    def __init__(self, engine: Any) -> None:
        self._engine = engine

    @staticmethod
    def _naive_utc(value: Any) -> Any:
        if isinstance(value, datetime) and value.tzinfo is not None:
            return value.astimezone(timezone.utc).replace(tzinfo=None)
        return value

    @staticmethod
    def _jsonable(value: Any) -> Any:
        return value.isoformat() if isinstance(value, datetime) else value

    def _row_dict(self, row: Any) -> dict[str, Any]:
        out = dict(row.data or {})
        out["id"] = row.id
        for key in self._COLUMNS:
            value = getattr(row, key)
            if isinstance(value, datetime) and value.tzinfo is None:
                value = value.replace(tzinfo=timezone.utc)
            out[key] = value
        return _normalize_run_dict(out)

    def create_run(self, run: dict[str, Any]) -> None:
        from app.models.admin_cron_run import AdminCronRun, AdminCronRunLog
        from sqlmodel import Session, delete, select

        data = {k: self._jsonable(v) for k, v in run.items() if k not in self._COLUMNS and k != "id"}
        started = self._naive_utc(run.get("started_at") or datetime.now(timezone.utc))
        with Session(self._engine) as session:
            cutoff = datetime.now(timezone.utc).replace(tzinfo=None) - timedelta(seconds=RUN_TTL_SECONDS)
            old = [r.id for r in session.exec(select(AdminCronRun).where(AdminCronRun.started_at < cutoff)).all()]
            if old:
                session.exec(delete(AdminCronRunLog).where(AdminCronRunLog.run_id.in_(old)))
                session.exec(delete(AdminCronRun).where(AdminCronRun.id.in_(old)))
            session.add(AdminCronRun(
                id=str(run["id"]), job_type=str(run["job_type"]), status=str(run.get("status") or "pending"),
                started_at=started, finished_at=self._naive_utc(run.get("finished_at")),
                cancel_requested=bool(run.get("cancel_requested")), data=data,
            ))
            session.commit()

    def update_run(self, run_id: str, **fields: Any) -> None:
        from app.models.admin_cron_run import AdminCronRun
        from sqlmodel import Session

        with Session(self._engine) as session:
            row = session.get(AdminCronRun, run_id)
            if row is None:
                return
            data = dict(row.data or {})
            for key, value in fields.items():
                if key in self._COLUMNS:
                    setattr(row, key, self._naive_utc(value))
                else:
                    data[key] = self._jsonable(value)
            row.data = data
            session.add(row)
            session.commit()

    def get_run(self, run_id: str) -> Optional[dict[str, Any]]:
        from app.models.admin_cron_run import AdminCronRun
        from sqlmodel import Session

        with Session(self._engine) as session:
            row = session.get(AdminCronRun, run_id)
            return None if row is None else self._row_dict(row)

    def list_runs(self, *, limit: int) -> list[dict[str, Any]]:
        from app.models.admin_cron_run import AdminCronRun
        from sqlmodel import Session, select

        with Session(self._engine) as session:
            rows = session.exec(select(AdminCronRun).order_by(AdminCronRun.started_at.desc()).limit(limit)).all()
            return [self._row_dict(r) for r in rows]

    def append_log(self, run_id: str, line: str) -> None:
        from app.models.admin_cron_run import AdminCronRunLog
        from sqlmodel import Session

        with Session(self._engine) as session:
            session.add(AdminCronRunLog(run_id=run_id, line=line))
            session.commit()

    def get_logs(self, run_id: str, cursor: int) -> tuple[list[str], int]:
        from app.models.admin_cron_run import AdminCronRunLog
        from sqlmodel import Session, select

        with Session(self._engine) as session:
            lines = list(session.exec(
                select(AdminCronRunLog.line).where(AdminCronRunLog.run_id == run_id)
                .order_by(AdminCronRunLog.id).offset(cursor)
            ).all())
        return lines, cursor + len(lines)

    def request_cancel(self, run_id: str) -> None:
        self.update_run(run_id, cancel_requested=True)

    def is_cancel_requested(self, run_id: str) -> bool:
        run = self.get_run(run_id)
        return bool(run and run.get("cancel_requested"))

    def get_active_run_id(self, job_type: str) -> Optional[str]:
        from app.models.admin_cron_run import AdminCronRun
        from sqlmodel import Session, select

        cutoff = datetime.now(timezone.utc).replace(tzinfo=None) - timedelta(seconds=RUN_TTL_SECONDS)
        with Session(self._engine) as session:
            return session.exec(
                select(AdminCronRun.id).where(
                    AdminCronRun.job_type == job_type,
                    AdminCronRun.status.in_(list(ACTIVE_STATUSES)),
                    AdminCronRun.started_at >= cutoff,
                ).order_by(AdminCronRun.started_at.desc()).limit(1)
            ).first()

    def set_active_run(self, job_type: str, run_id: str) -> None:
        """Nothing to store: the active run follows from the run's status."""

    def clear_active_run(self, job_type: str, run_id: str) -> None:
        """Nothing to store: the active run follows from the run's status."""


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
