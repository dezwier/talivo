"""
Leaderboard schemas for community page.
"""
from enum import Enum
from typing import List

from pydantic import BaseModel

from app.schemas.auth import PublicUserResponse


class TimeFrame(str, Enum):
    """Time frame for leaderboard filtering."""
    WEEK = "week"
    MONTH = "month"
    YEAR = "year"


class Subject(str, Enum):
    """What a ranking or a trophy counts: the script's symbols, vocabulary words,
    phrases (sentence cards) or the course's rules."""
    SYMBOLS = "symbols"
    WORDS = "words"
    PHRASES = "phrases"
    RULES = "rules"


class LeaderboardEntry(BaseModel):
    """A single entry in the leaderboard."""
    user: PublicUserResponse
    count: int  # Words, symbols, phrases or rules learned or graduated in the period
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
