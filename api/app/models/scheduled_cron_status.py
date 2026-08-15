"""Last-run status for platform-scheduled jobs in crons.yaml."""
from __future__ import annotations

from datetime import datetime
from typing import Optional

from sqlmodel import Field, SQLModel


class ScheduledCronStatus(SQLModel, table=True):
    __tablename__ = "scheduled_cron_status"  # type: ignore[assignment]

    job_id: str = Field(primary_key=True, max_length=64)
    last_started_at: datetime
    last_finished_at: Optional[datetime] = None
    last_ok_at: Optional[datetime] = None
    last_exit_code: Optional[int] = None
    last_duration_s: Optional[float] = None
