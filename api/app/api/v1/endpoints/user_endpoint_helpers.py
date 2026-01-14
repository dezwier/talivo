"""
Helper functions and models for user endpoints.
Extracted from users.py to reduce file size and improve maintainability.
"""
from datetime import datetime, timezone, timedelta
from typing import Optional, List
from pydantic import BaseModel
from app.schemas.auth import UserResponse
from app.schemas.leaderboard import TimeFrame


def get_time_frame_start(time_frame: TimeFrame) -> Optional[datetime]:
    """Get the start datetime for a given time frame."""
    now = datetime.now(timezone.utc)
    
    if time_frame == TimeFrame.ALL_TIME:
        return None
    elif time_frame == TimeFrame.WEEK:
        # Get Monday 00:00:00 of current week
        days_since_monday = now.weekday()  # Monday is 0
        monday = now.replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=days_since_monday)
        return monday
    elif time_frame == TimeFrame.MONTH:
        # Get 1st day of current month 00:00:00
        first_day = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
        return first_day
    else:
        return None


class UserLanguageStat(BaseModel):
    """Statistics for a user's language."""
    language_code: str
    lemma_count: int
    unique_words_count: int


class UserWithStatsResponse(BaseModel):
    """User with statistics for leaderboard."""
    user: UserResponse
    top_language: Optional[str] = None  # Language code with most words
    top_language_lemma_count: int = 0
    top_language_words_count: int = 0
    total_words_learned: int = 0  # Sum of all unique words across all languages
    language_stats: List[UserLanguageStat] = []


class UsersResponse(BaseModel):
    """Response for users list."""
    users: List[UserWithStatsResponse]
