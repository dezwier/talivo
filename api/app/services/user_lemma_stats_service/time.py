"""Lesson time per language and day: what the practice calendar shows and day streaks count."""

from collections import defaultdict
from datetime import date, datetime, timedelta, timezone
from typing import Dict, List, Optional
from zoneinfo import ZoneInfo

from sqlmodel import Session, select

from app.models.models import Lesson, User
from app.schemas.user_lemma_script import PracticeDailyData


def user_zone(user: Optional[User]) -> ZoneInfo:
    """The user's own timezone; UTC when unknown."""
    try:
        return ZoneInfo(((user.timezone if user else None) or "UTC").strip())
    except Exception:
        return ZoneInfo("UTC")


def local_day(moment: datetime, zone: ZoneInfo) -> date:
    """The day ``moment`` (stored as naive UTC) falls on in ``zone``."""
    aware = moment if moment.tzinfo else moment.replace(tzinfo=timezone.utc)
    return aware.astimezone(zone).date()


def lesson_minutes_by_language_and_day(
    session: Session, user: Optional[User], *, user_id: int, cutoff_date: Optional[date] = None
) -> Dict[str, Dict[date, int]]:
    """Whole minutes of lessons per language and day: every lesson counts, of symbols, words or
    rules, in any language. A lesson belongs to the day it ended on, the user's own day."""
    zone = user_zone(user)
    query = select(Lesson.learning_language, Lesson.start_time, Lesson.end_time).where(
        Lesson.user_id == user_id,
        Lesson.end_time.isnot(None),  # type: ignore[union-attr]
        Lesson.start_time.isnot(None),  # type: ignore[union-attr]
    )
    if cutoff_date is not None:
        # A day early: a lesson that ended late on the day before the cutoff in UTC can be on
        # the cutoff day for the user.
        query = query.where(Lesson.end_time >= datetime.combine(cutoff_date - timedelta(days=1), datetime.min.time()))
    minutes: Dict[str, Dict[date, float]] = defaultdict(lambda: defaultdict(float))
    for language, start, end in session.exec(query).all():
        day = local_day(end, zone)
        if cutoff_date is not None and day < cutoff_date:
            continue
        minutes[language][day] += (end - start).total_seconds() / 60
    return {
        language: {day: int(total) for day, total in days.items()}
        for language, days in minutes.items()
    }


def minutes_by_day(by_language: Dict[str, Dict[date, int]]) -> Dict[date, int]:
    """A day's minutes over all languages, as the calendar adds them up."""
    total: Dict[date, int] = defaultdict(int)
    for days in by_language.values():
        for day, count in days.items():
            total[day] += count
    return dict(total)


def merge_time_by_language_and_date(
    *,
    session: Session,
    user_id: int,
    cutoff_date: date,
) -> Dict[str, List[PracticeDailyData]]:
    """Lesson time as per-language daily totals, for the practice calendar."""
    by_language = lesson_minutes_by_language_and_day(
        session, session.get(User, user_id), user_id=user_id, cutoff_date=cutoff_date
    )
    return {
        language: [
            PracticeDailyData(date=day.isoformat(), count=count) for day, count in sorted(days.items())
        ]
        for language, days in sorted(by_language.items())
    }
