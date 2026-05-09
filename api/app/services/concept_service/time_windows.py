"""
Per-user calendar windows for quota / aggregation queries.

The server is authoritative on actual time; the user's timezone only chooses
which calendar day or ISO week "today"/"this week" belongs to. Both helpers
return naive UTC datetimes (the rest of the schema stores naive UTC), and a
half-open `[start, end)` interval suitable for `created_at >= start AND
created_at < end` queries.

Accepted ``timezone_str`` formats:
- IANA name (e.g. ``"Europe/Brussels"``)
- ``"offset:MINUTES"`` (e.g. ``"offset:60"`` for UTC+1) sent by the device
- ``None`` / empty / unparseable → fall back to UTC
"""
from __future__ import annotations

from datetime import datetime, time, timedelta, timezone
from typing import Optional
from zoneinfo import ZoneInfo


def user_today_utc_range(timezone_str: Optional[str]) -> tuple[datetime, datetime]:
    """Return ``(start_naive, end_naive)`` in UTC for "today" in the user's timezone."""
    now_utc = datetime.now(timezone.utc)
    try:
        if timezone_str and timezone_str.strip():
            s = timezone_str.strip()
            # Device sent UTC offset in minutes (e.g. "offset:60" for UTC+1)
            if s.startswith("offset:"):
                try:
                    offset_minutes = int(s.split(":", 1)[1])
                    offset_minutes = max(-720, min(720, offset_minutes))  # clamp
                    user_now = now_utc + timedelta(minutes=offset_minutes)
                    user_date = user_now.date()
                    # Midnight user's day in UTC: user_date 00:00 - offset
                    start_naive = datetime(
                        user_date.year, user_date.month, user_date.day
                    ) - timedelta(minutes=offset_minutes)
                    end_naive = start_naive + timedelta(days=1)
                    return (start_naive, end_naive)
                except (ValueError, IndexError):
                    pass
            else:
                tz = ZoneInfo(s)
                user_now = now_utc.astimezone(tz)
                user_date = user_now.date()
                start_local = datetime.combine(user_date, time(0, 0, 0), tzinfo=tz)
                end_local = start_local + timedelta(days=1)
                start_utc = start_local.astimezone(timezone.utc)
                end_utc = end_local.astimezone(timezone.utc)
                return (start_utc.replace(tzinfo=None), end_utc.replace(tzinfo=None))
    except Exception:
        pass
    # Fallback: UTC today
    start_utc = now_utc.replace(hour=0, minute=0, second=0, microsecond=0)
    end_utc = start_utc + timedelta(days=1)
    return (start_utc.replace(tzinfo=None), end_utc.replace(tzinfo=None))


def user_this_week_utc_range(timezone_str: Optional[str]) -> tuple[datetime, datetime]:
    """Return ``(start_naive, end_naive)`` in UTC for the current ISO week (Monday 00:00 – next Monday 00:00) in the user's timezone."""
    now_utc = datetime.now(timezone.utc)
    try:
        if timezone_str and timezone_str.strip():
            s = timezone_str.strip()
            if s.startswith("offset:"):
                try:
                    offset_minutes = int(s.split(":", 1)[1])
                    offset_minutes = max(-720, min(720, offset_minutes))
                    user_now = now_utc + timedelta(minutes=offset_minutes)
                    user_date = user_now.date()
                    # Monday of ISO week: weekday() is 0=Monday in Python
                    days_since_monday = user_date.weekday()
                    monday = user_date - timedelta(days=days_since_monday)
                    start_naive = datetime(
                        monday.year, monday.month, monday.day
                    ) - timedelta(minutes=offset_minutes)
                    end_naive = start_naive + timedelta(days=7)
                    return (start_naive, end_naive)
                except (ValueError, IndexError):
                    pass
            else:
                tz = ZoneInfo(s)
                user_now = now_utc.astimezone(tz)
                user_date = user_now.date()
                days_since_monday = user_date.weekday()
                monday = user_date - timedelta(days=days_since_monday)
                start_local = datetime.combine(monday, time(0, 0, 0), tzinfo=tz)
                end_local = start_local + timedelta(days=7)
                start_utc = start_local.astimezone(timezone.utc)
                end_utc = end_local.astimezone(timezone.utc)
                return (start_utc.replace(tzinfo=None), end_utc.replace(tzinfo=None))
    except Exception:
        pass
    # Fallback: UTC week (Monday 00:00)
    start_utc = now_utc.replace(hour=0, minute=0, second=0, microsecond=0)
    days_since_monday = start_utc.date().weekday()
    start_utc = start_utc - timedelta(days=days_since_monday)
    end_utc = start_utc + timedelta(days=7)
    return (start_utc.replace(tzinfo=None), end_utc.replace(tzinfo=None))


# Underscore aliases preserved for any caller that imported the private names
# during the transition; remove once no callers remain (`grep _user_today_utc_range`).
_user_today_utc_range = user_today_utc_range
_user_this_week_utc_range = user_this_week_utc_range
