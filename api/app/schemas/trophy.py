"""Trophy API schemas."""
from typing import List, Optional

from pydantic import BaseModel


class TrophyResponse(BaseModel):
    """A single trophy (leaderboard award)."""
    id: int
    category: str  # "learn" | "graduate" (legacy "write" no longer awarded)
    subject: str = "words"  # "symbols" | "words" | "phrases" | "rules"
    period_type: str  # "week" | "month" | "year"
    period_start: str  # ISO date string
    language_code: Optional[str] = None  # None = all languages
    rank: int  # 1, 2, or 3


class TrophiesResponse(BaseModel):
    """List of trophies for a user."""
    trophies: List[TrophyResponse]
