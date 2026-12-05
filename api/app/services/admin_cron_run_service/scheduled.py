"""Persist and query 7-day history for YAML-scheduled cron jobs."""
from __future__ import annotations

import logging
import re
import uuid
from contextvars import ContextVar
from datetime import datetime, timedelta, timezone
from typing import Any, Optional

from sqlalchemy import desc
from sqlmodel import Session, col, select

from app.core.database import engine
from app.models.scheduled_cron_run import ScheduledCronRun

logger = logging.getLogger(__name__)

HISTORY_DAYS = 7
RUNS_PER_JOB_CAP = 200
HUNG_AFTER = timedelta(hours=6)
SUMMARY_MAX_CHARS = 2000
_FAILED_IN_SUMMARY = re.compile(r"\bfailed=(\d+)\b")

_current_summary: ContextVar[Optional[str]] = ContextVar(
    "scheduled_cron_run_summary", default=None
)


def set_run_summary(*parts: str | None) -> None:
    """Record a short hover blurb for the cron run currently in progress."""
    lines: list[str] = []
    for part in parts:
        if part is None:
            continue
        for line in str(part).splitlines():
            text = line.strip()
            if text:
                lines.append(text)
    joined = "\n".join(lines)
    _current_summary.set(joined[:SUMMARY_MAX_CHARS] if joined else None)


def take_run_summary() -> Optional[str]:
    text = _current_summary.get()
    _current_summary.set(None)
    return text


def _naive_utc(dt: datetime) -> datetime:
    if dt.tzinfo is not None:
        return dt.astimezone(timezone.utc).replace(tzinfo=None)
    return dt


def _aware_utc(dt: Optional[datetime]) -> Optional[datetime]:
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def last_started(job_id: str) -> Optional[datetime]:
    """When the job last started (UTC), for the scheduler's "is it due" check."""
    with Session(engine) as session:
        row = session.exec(
            select(ScheduledCronRun.started_at)
            .where(ScheduledCronRun.job_id == job_id)
            .order_by(desc(ScheduledCronRun.started_at))
            .limit(1)
        ).first()
    return _aware_utc(row) if row is not None else None


def record_job_start(job_id: str, started_at: datetime | None = None) -> str:
    started = _naive_utc(started_at or datetime.now(timezone.utc))
    run_id = str(uuid.uuid4())
    with Session(engine) as session:
        session.add(
            ScheduledCronRun(
                id=run_id,
                job_id=job_id,
                started_at=started,
            )
        )
        session.commit()
    return run_id


def record_job_finish(
    job_id: str,
    *,
    finished_at: datetime | None = None,
    exit_code: int,
    duration_s: float,
    summary: str | None = None,
) -> None:
    finished = _naive_utc(finished_at or datetime.now(timezone.utc))
    duration = round(float(duration_s), 3)
    with Session(engine) as session:
        row = session.exec(
            select(ScheduledCronRun)
            .where(ScheduledCronRun.job_id == job_id)
            .where(col(ScheduledCronRun.finished_at).is_(None))
            .order_by(desc(ScheduledCronRun.started_at))
        ).first()
        if row is None:
            row = ScheduledCronRun(
                id=str(uuid.uuid4()),
                job_id=job_id,
                started_at=finished,
            )
            session.add(row)
        row.finished_at = finished
        row.exit_code = int(exit_code)
        row.duration_s = duration
        if summary is not None:
            row.summary = summary[:SUMMARY_MAX_CHARS] if summary else None
        session.add(row)
        session.commit()


def summary_reports_failure(summary: str | None) -> bool:
    """True when a job wrote `failed=N` with N > 0, even if the process exited 0."""
    if not summary:
        return False
    match = _FAILED_IN_SUMMARY.search(summary)
    return match is not None and int(match.group(1)) > 0


def run_finished_failed(row: ScheduledCronRun) -> bool:
    """True when the job process itself failed. Item-level errors are partial."""
    if row.finished_at is None:
        return False
    return row.exit_code not in (None, 0)


def run_finished_partial(row: ScheduledCronRun) -> bool:
    """True when the job completed but skipped some items (`failed=N`, N > 0)."""
    if row.finished_at is None:
        return False
    if run_finished_failed(row):
        return False
    return summary_reports_failure(row.summary)


def prune_older_than(*, days: int = HISTORY_DAYS, now: datetime | None = None) -> int:
    cutoff = _naive_utc(now or datetime.now(timezone.utc)) - timedelta(days=days)
    with Session(engine) as session:
        rows = session.exec(
            select(ScheduledCronRun).where(ScheduledCronRun.started_at < cutoff)
        ).all()
        deleted = 0
        for row in rows:
            session.delete(row)
            deleted += 1
        if deleted:
            session.commit()
    return deleted


def list_runs_since(
    *,
    since: datetime,
    job_id: str | None = None,
    cap_per_job: int = RUNS_PER_JOB_CAP,
) -> dict[str, list[ScheduledCronRun]]:
    cutoff = _naive_utc(since)
    with Session(engine) as session:
        stmt = select(ScheduledCronRun).where(ScheduledCronRun.started_at >= cutoff)
        if job_id:
            stmt = stmt.where(ScheduledCronRun.job_id == job_id)
        stmt = stmt.order_by(desc(ScheduledCronRun.started_at))
        rows = session.exec(stmt).all()
    grouped: dict[str, list[ScheduledCronRun]] = {}
    for row in rows:
        bucket = grouped.setdefault(row.job_id, [])
        if len(bucket) >= cap_per_job:
            continue
        bucket.append(row)
    return grouped


def run_status(row: ScheduledCronRun | None, *, now: datetime | None = None) -> str:
    if row is None:
        return "never"
    finished = _aware_utc(row.finished_at)
    started = _aware_utc(row.started_at)
    now_u = _aware_utc(now) or datetime.now(timezone.utc)
    if finished is None:
        if started is not None and now_u - started < HUNG_AFTER:
            return "running"
        return "failed"
    if row.exit_code not in (None, 0):
        return "failed"
    if summary_reports_failure(row.summary):
        return "partial"
    return "ok"


def _run_payload(row: ScheduledCronRun) -> dict[str, Any]:
    return {
        "id": row.id,
        "started_at": _aware_utc(row.started_at),
        "finished_at": _aware_utc(row.finished_at),
        "exit_code": row.exit_code,
        "duration_s": round(float(row.duration_s), 3) if row.duration_s is not None else None,
        "summary": row.summary,
    }


def build_cron_history_snapshot(
    *,
    now: datetime | None = None,
    job_id: str | None = None,
) -> dict[str, Any]:
    from app.crons.config import load_cron_config

    captured = now or datetime.now(timezone.utc)
    since = captured - timedelta(days=HISTORY_DAYS)
    try:
        jobs = load_cron_config().jobs
    except Exception:
        logger.warning("Could not load cron config for history snapshot", exc_info=True)
        jobs = []
    try:
        grouped = list_runs_since(since=since, job_id=job_id)
    except Exception:
        logger.warning("Could not load scheduled cron history", exc_info=True)
        grouped = {}

    items: list[dict[str, Any]] = []
    for job in jobs:
        if job_id and job.id != job_id:
            continue
        runs = grouped.get(job.id, [])
        latest = runs[0] if runs else None
        ok_n = sum(
            1
            for r in runs
            if r.finished_at is not None
            and not run_finished_failed(r)
            and not run_finished_partial(r)
        )
        partial_n = sum(1 for r in runs if run_finished_partial(r))
        fail_n = sum(1 for r in runs if run_finished_failed(r))
        items.append(
            {
                "id": job.id,
                "enabled": job.enabled,
                "schedule": job.schedule,
                "status": run_status(latest, now=captured),
                "last_started_at": _aware_utc(latest.started_at) if latest else None,
                "last_finished_at": _aware_utc(latest.finished_at) if latest else None,
                "last_exit_code": latest.exit_code if latest else None,
                "last_duration_s": (
                    round(float(latest.duration_s), 3)
                    if latest is not None and latest.duration_s is not None
                    else None
                ),
                "ok_n": ok_n,
                "partial_n": partial_n,
                "fail_n": fail_n,
                "runs": [_run_payload(row) for row in runs],
            }
        )
    return {"captured_at": captured, "since": since, "jobs": items}
