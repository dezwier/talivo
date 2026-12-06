"""Persist and query 7-day history for YAML-scheduled cron jobs."""
from __future__ import annotations

import logging
import re
import uuid
from contextvars import ContextVar
from datetime import datetime, timedelta, timezone
from typing import Optional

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
