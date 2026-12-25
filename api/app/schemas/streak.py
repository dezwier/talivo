"""Streak API schema."""
from pydantic import BaseModel


class StreaksResponse(BaseModel):
    """A user's streaks: right answers in a row, and days in a row with enough practice."""
    answer_streak: int  # right answers in a row right now, across lessons and subjects
    answer_streak_best: int  # the longest such run ever
    day_streak: int  # days in a row with day_streak_minutes of lessons, up to today or yesterday
    day_streak_best: int  # the longest such run ever
    day_streak_minutes: int  # what a day needs to count
    practiced_today: bool  # today counts already; else the day streak ends tonight
    minutes_today: int
