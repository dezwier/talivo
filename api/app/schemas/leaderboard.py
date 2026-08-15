"""
Leaderboard schemas for community page.
"""
from pydantic import BaseModel
from typing import List, Optional
from enum import Enum
from app.schemas.auth import PublicUserResponse


class TimeFrame(str, Enum):
    """Time frame for leaderboard filtering."""
    WEEK = "week"
    MONTH = "month"
    YEAR = "year"


class LeaderboardEntry(BaseModel):
    """A single entry in the leaderboard."""
    user: PublicUserResponse
    count: int  # Number of cards made or words learned
    rank: int  # Rank in the leaderboard (1-based)


class LeaderboardResponse(BaseModel):
    """Response for leaderboard endpoints."""
    entries: List[LeaderboardEntry]
    total: int  # Total number of users in leaderboard
    page: int  # Current page (1-based)
    page_size: int  # Items per page
    total_pages: int  # Total number of pages


class UserLanguageStat(BaseModel):
    """Statistics for a user's language."""
    language_code: str
    lemma_count: int
    unique_words_count: int


class UserWithStatsResponse(BaseModel):
    """User with statistics for leaderboard."""
    user: PublicUserResponse
    top_language: Optional[str] = None  # Language code with most words
    top_language_lemma_count: int = 0
    top_language_words_count: int = 0
    total_words_learned: int = 0  # Sum of all unique words across all languages
    language_stats: List[UserLanguageStat] = []


class UsersResponse(BaseModel):
    """Response for users list."""
    users: List[UserWithStatsResponse]
