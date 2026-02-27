"""
Flashcard export log for weekly quota. One row per export.
Used to count "exported this week" for free users.
"""
from sqlmodel import SQLModel, Field
from typing import Optional
from datetime import datetime


class FlashcardExportLog(SQLModel, table=True):
    """Log of flashcard exports for weekly quota (free users)."""
    __tablename__ = "flashcard_export_log"  # type: ignore[assignment]

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(..., foreign_key="user.id")
    created_at: datetime = Field(...)  # UTC, when the export was performed
