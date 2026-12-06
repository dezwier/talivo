"""
Concept creation log for daily quota. One row per concept creation.
Used to count "created today" regardless of later deletions.
"""
from datetime import datetime
from typing import Optional

from sqlmodel import Field, SQLModel


class ConceptCreationLog(SQLModel, table=True):
    """Log of concept creations for daily quota (deletions do not affect count)."""
    __tablename__ = "concept_creation_log"  # type: ignore[assignment]

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(..., foreign_key="user.id")
    created_at: datetime = Field(...)  # UTC, when the concept was created
