"""
Grammar breakdown usage log for daily quota. One row per breakdown request.
Used to count "used today" for quota enforcement.
"""
from datetime import datetime
from typing import Optional

from sqlmodel import Field, SQLModel


class GrammarBreakdownUsageLog(SQLModel, table=True):
    """Log of grammar breakdown requests for daily quota."""
    __tablename__ = "grammar_breakdown_usage_log"  # type: ignore[assignment]

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(..., foreign_key="user.id")
    created_at: datetime = Field(...)  # UTC, when the breakdown was requested
