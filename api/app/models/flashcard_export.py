"""
A flashcard export the user asked for: what to print, and the PDF once the worker made it.

The job's execution state (pending, running, progress) lives on its lfd_jobs row
(``job_id``); this row keeps what outlives the job: the request, the file, the outcome.
See docs/flashcard-export.md.
"""
from datetime import datetime
from typing import Any, Optional

from sqlalchemy import JSON, Column
from sqlmodel import Field, SQLModel


class FlashcardExport(SQLModel, table=True):
    __tablename__ = "flashcard_export"  # type: ignore[assignment]

    id: str = Field(primary_key=True, max_length=36)  # uuid4: also the file's storage folder
    user_id: int = Field(foreign_key="user.id", index=True)
    created_at: datetime = Field(default_factory=datetime.utcnow)  # naive UTC
    job_id: Optional[str] = Field(default=None, max_length=36)
    # The request: concept ids in print order (at most 1500) and the layout options.
    concept_ids: list[int] = Field(sa_column=Column(JSON, nullable=False))
    options: dict[str, Any] = Field(sa_column=Column(JSON, nullable=False))
    card_count: int = Field(default=0)  # cards asked for; printed_count once done
    printed_count: Optional[int] = Field(default=None)
    # The result: set by the worker.
    file_key: Optional[str] = Field(default=None, max_length=255)
    file_size: Optional[int] = Field(default=None)
    page_count: Optional[int] = Field(default=None)
    finished_at: Optional[datetime] = Field(default=None)
    error: Optional[str] = Field(default=None, max_length=500)
    # The file is deleted at expires_at; the row stays in the user's history as expired.
    expires_at: Optional[datetime] = Field(default=None)
    file_deleted_at: Optional[datetime] = Field(default=None)
    # The weekly-quota row this export used (free users), given back when it fails.
    quota_log_id: Optional[int] = Field(default=None)
