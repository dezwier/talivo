"""
Trophy model - one row per awarded leaderboard trophy (top 3 per learning language or all languages, per category per period).
"""
from datetime import datetime
from typing import TYPE_CHECKING, Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, Relationship, SQLModel

if TYPE_CHECKING:
    from app.models.user import User


class Trophy(SQLModel, table=True):
    """Trophy table - stores awarded trophies (permanent, never revoked)."""
    __tablename__ = "trophy"
    __table_args__ = (
        UniqueConstraint(
            "user_id", "category", "period_type", "period_start", "language_code",
            name="uq_trophy_user_category_period_lang",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    category: str = Field(index=True)  # "learn" | "graduate" (legacy "write" no longer awarded)
    period_type: str = Field(index=True)  # "week" | "month" | "year"
    period_start: datetime = Field(index=True)  # Monday 00:00 UTC (week), 1st 00:00 (month), Jan 1 00:00 (year)
    rank: int = Field()  # 1, 2, or 3
    # None = "all languages" (global top 3); else learning language code (e.g. "en", "es") for top 3 per language
    language_code: Optional[str] = Field(default=None, index=True)

    # Relationships
    user: Optional["User"] = Relationship(back_populates="trophies")
