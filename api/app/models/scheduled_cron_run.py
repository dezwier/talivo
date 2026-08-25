"""Append-only history for platform-scheduled cron runs."""
from __future__ import annotations

from datetime import datetime
from typing import Optional

from sqlalchemy import Column, Index, Text
from sqlmodel import Field, SQLModel


class ScheduledCronRun(SQLModel, table=True):
    __tablename__ = "scheduled_cron_run"  # type: ignore[assignment]
    __table_args__ = (
        Index("ix_scheduled_cron_run_job_started", "job_id", "started_at"),
    )

    id: str = Field(primary_key=True, max_length=36)
    job_id: str = Field(index=True, max_length=64)
    started_at: datetime
    finished_at: Optional[datetime] = None
    exit_code: Optional[int] = None
    duration_s: Optional[float] = None
    summary: Optional[str] = Field(default=None, sa_column=Column(Text, nullable=True))
