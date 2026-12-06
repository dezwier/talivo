"""Admin-started prefill runs (Cards tab) and their log lines; see admin_cron_run_service.

Kept 7 days. The job that executes a run is a row in `lfd_jobs` (queue "admin").
"""
from __future__ import annotations

from datetime import datetime
from typing import Any, Optional

from sqlalchemy import JSON, Column, Index, Text
from sqlmodel import Field, SQLModel


class AdminCronRun(SQLModel, table=True):
    __tablename__ = "admin_cron_run"  # type: ignore[assignment]
    __table_args__ = (Index("ix_admin_cron_run_job_type_status", "job_type", "status"),)

    id: str = Field(primary_key=True, max_length=64)
    job_type: str = Field(max_length=64)
    status: str = Field(max_length=20)
    started_at: datetime = Field(index=True)
    finished_at: Optional[datetime] = None
    cancel_requested: bool = False
    data: dict[str, Any] = Field(sa_column=Column(JSON, nullable=False))


class AdminCronRunLog(SQLModel, table=True):
    __tablename__ = "admin_cron_run_log"  # type: ignore[assignment]

    id: Optional[int] = Field(default=None, primary_key=True)
    run_id: str = Field(index=True, max_length=64)
    line: str = Field(sa_column=Column(Text, nullable=False))
