"""
Calendar windows used by leaderboards and trophies.

Different from :mod:`app.services.concept_service.time_windows` (which is per
*user* timezone for quotas): here the windows are global UTC because
leaderboards and trophies use a single shared calendar.
"""
from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Optional, Tuple

from app.schemas.leaderboard import TimeFrame


def get_time_frame_start(time_frame: TimeFrame) -> Optional[datetime]:
    """Start datetime for the current week/month/year (UTC). ``None`` for unknown frames."""
    now = datetime.now(timezone.utc)

    if time_frame == TimeFrame.WEEK:
        days_since_monday = now.weekday()  # Monday is 0
        monday = now.replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(
            days=days_since_monday
        )
        return monday
    if time_frame == TimeFrame.MONTH:
        return now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    if time_frame == TimeFrame.YEAR:
        return now.replace(month=1, day=1, hour=0, minute=0, second=0, microsecond=0)
    return None


def get_time_frame_range(
    time_frame: TimeFrame, period_offset: int
) -> Tuple[Optional[datetime], Optional[datetime]]:
    """Return ``(start, end)`` UTC for a time frame at the given offset.

    ``period_offset`` 0 = current period (``end`` is now, open period); -1 =
    previous full period; -2 = two ago; etc. Returns ``(None, None)`` for
    positive offsets (future) or unknown frames.
    """
    if period_offset > 0:
        return (None, None)
    now = datetime.now(timezone.utc)
    if time_frame == TimeFrame.WEEK:
        days_since_monday = now.weekday()
        this_monday = now.replace(
            hour=0, minute=0, second=0, microsecond=0
        ) - timedelta(days=days_since_monday)
        if period_offset == 0:
            return (this_monday, now)
        start = this_monday + timedelta(days=period_offset * 7)
        end = this_monday + timedelta(days=(period_offset + 1) * 7)
        return (start, end)
    if time_frame == TimeFrame.MONTH:
        first_this_month = now.replace(
            day=1, hour=0, minute=0, second=0, microsecond=0
        )
        if period_offset == 0:
            return (first_this_month, now)
        year, month = now.year, now.month
        for _ in range(abs(period_offset)):
            month -= 1
            if month < 1:
                month += 12
                year -= 1
        start = datetime(year, month, 1, 0, 0, 0, 0, tzinfo=timezone.utc)
        end_month = month + 1
        end_year = year
        if end_month > 12:
            end_month = 1
            end_year += 1
        end = datetime(end_year, end_month, 1, 0, 0, 0, 0, tzinfo=timezone.utc)
        return (start, end)
    if time_frame == TimeFrame.YEAR:
        first_this_year = now.replace(
            month=1, day=1, hour=0, minute=0, second=0, microsecond=0
        )
        if period_offset == 0:
            return (first_this_year, now)
        year = now.year + period_offset
        start = datetime(year, 1, 1, 0, 0, 0, 0, tzinfo=timezone.utc)
        end = datetime(year + 1, 1, 1, 0, 0, 0, 0, tzinfo=timezone.utc)
        return (start, end)
    return (None, None)
