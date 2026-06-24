"""Admin-triggered prefill cron run metadata and logs."""
from __future__ import annotations

from datetime import datetime
from typing import Optional

from sqlmodel import Field, SQLModel


class AdminCronRun(SQLModel, table=True):
    __tablename__ = "admin_cron_run"  # type: ignore[assignment]

    id: str = Field(primary_key=True, max_length=36)
    job_type: str = Field(index=True, max_length=64)
    status: str = Field(index=True, max_length=32)
    max_items: int
    matched_concept_count: int = Field(default=0, ge=0)
    admin_user_id: Optional[int] = Field(default=None, foreign_key="user.id")
    exit_code: Optional[int] = None
    stats_json: Optional[str] = None
    filters_json: Optional[str] = None
    cancel_requested: bool = Field(default=False)
    started_at: datetime
    finished_at: Optional[datetime] = None


class AdminCronRunLog(SQLModel, table=True):
    __tablename__ = "admin_cron_run_log"  # type: ignore[assignment]

    id: Optional[int] = Field(default=None, primary_key=True)
    run_id: str = Field(foreign_key="admin_cron_run.id", index=True, max_length=36)
    line: str
    created_at: datetime
