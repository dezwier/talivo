"""Persist and snapshot last-run status for YAML-scheduled cron jobs."""
from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from typing import Any, Optional

from croniter import croniter
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.config import CronJobDef, load_cron_config
from app.models.scheduled_cron_status import ScheduledCronStatus

logger = logging.getLogger(__name__)

# Container start is often 1+ minutes late; wait this long after the due fire.
OVERDUE_GRACE = timedelta(minutes=10)
# Unfinished start older than this is a hung/crashed process, not "running".
HUNG_AFTER = timedelta(hours=6)

ScheduledJobStatus = str  # disabled | ok | running | failed | overdue | never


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


def record_job_start(job_id: str, started_at: datetime | None = None) -> None:
    started = _naive_utc(started_at or datetime.now(timezone.utc))
    with Session(engine) as session:
        row = session.get(ScheduledCronStatus, job_id)
        if row is None:
            session.add(ScheduledCronStatus(job_id=job_id, last_started_at=started))
        else:
            row.last_started_at = started
            session.add(row)
        session.commit()


def record_job_finish(
    job_id: str,
    *,
    finished_at: datetime | None = None,
    exit_code: int,
    duration_s: float,
) -> None:
    finished = _naive_utc(finished_at or datetime.now(timezone.utc))
    duration = round(float(duration_s), 3)
    with Session(engine) as session:
        row = session.get(ScheduledCronStatus, job_id)
        if row is None:
            row = ScheduledCronStatus(job_id=job_id, last_started_at=finished)
            session.add(row)
        row.last_finished_at = finished
        row.last_exit_code = int(exit_code)
        row.last_duration_s = duration
        if exit_code == 0:
            row.last_ok_at = finished
        session.add(row)
        session.commit()


def load_last_runs() -> dict[str, ScheduledCronStatus]:
    with Session(engine) as session:
        rows = session.exec(select(ScheduledCronStatus)).all()
        return {row.job_id: row for row in rows}


def last_due_at(schedule: str, now: datetime) -> datetime:
    n = _naive_utc(now)
    prev = croniter(schedule, n).get_prev(datetime)
    return prev.replace(tzinfo=timezone.utc)


def classify_job_status(
    *,
    enabled: bool,
    schedule: str,
    last_started_at: Optional[datetime],
    last_finished_at: Optional[datetime],
    last_exit_code: Optional[int],
    now: datetime,
) -> ScheduledJobStatus:
    if not enabled:
        return "disabled"

    started = _aware_utc(last_started_at)
    finished = _aware_utc(last_finished_at)
    now_u = _aware_utc(now) or datetime.now(timezone.utc)

    if started is not None and (finished is None or started > finished):
        if now_u - started < HUNG_AFTER:
            return "running"
        return "failed"

    due = last_due_at(schedule, now_u)
    in_grace = now_u < due + OVERDUE_GRACE
    covered = started is not None and started >= due
    if not covered and not in_grace:
        return "overdue" if started is not None else "never"
    if started is None:
        return "never"
    if last_exit_code not in (None, 0):
        return "failed"
    return "ok"


def _row_payload(job: CronJobDef, row: Optional[ScheduledCronStatus], now: datetime) -> dict[str, Any]:
    started = row.last_started_at if row is not None else None
    finished = row.last_finished_at if row is not None else None
    exit_code = row.last_exit_code if row is not None else None
    status = classify_job_status(
        enabled=job.enabled,
        schedule=job.schedule,
        last_started_at=started,
        last_finished_at=finished,
        last_exit_code=exit_code,
        now=now,
    )
    duration = row.last_duration_s if row is not None else None
    if duration is not None:
        duration = round(float(duration), 3)
    return {
        "id": job.id,
        "enabled": job.enabled,
        "schedule": job.schedule,
        "status": status,
        "last_started_at": _aware_utc(started),
        "last_finished_at": _aware_utc(finished),
        "last_ok_at": _aware_utc(row.last_ok_at if row is not None else None),
        "last_exit_code": exit_code,
        "last_duration_s": duration,
    }


def build_scheduled_jobs_snapshot(now: datetime | None = None) -> list[dict[str, Any]]:
    captured = now or datetime.now(timezone.utc)
    try:
        jobs = load_cron_config().jobs
    except Exception:
        logger.warning("Could not load cron config for ops snapshot", exc_info=True)
        return []
    try:
        runs = load_last_runs()
    except Exception:
        logger.warning("Could not load scheduled cron status", exc_info=True)
        runs = {}
    return [_row_payload(job, runs.get(job.id), captured) for job in jobs]


def scheduled_job_hints(jobs: list[dict[str, Any]]) -> list[dict[str, str]]:
    overdue = [j["id"] for j in jobs if j.get("status") == "overdue"]
    failed = [j["id"] for j in jobs if j.get("status") == "failed"]
    hints: list[dict[str, str]] = []
    if overdue:
        names = ", ".join(overdue)
        hints.append(
            {
                "code": "cron_overdue",
                "severity": "warning",
                "message": (
                    f"{names} missed the last scheduled run. "
                    "Check that the Railway cron service is ticking every 15 minutes."
                ),
            }
        )
    if failed:
        names = ", ".join(failed)
        hints.append(
            {
                "code": "cron_failed",
                "severity": "warning",
                "message": (
                    f"{names} last finished with an error. "
                    "Open the cron service logs for that job id."
                ),
            }
        )
    return hints
