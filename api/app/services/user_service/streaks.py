"""
Streaks: right answers in a row, and days in a row with enough practice.

The answer streak runs across lessons and across symbols, words and rules: every recorded answer
(not a card that was only read: discoveries and summaries) adds one when it was right at the
first try, and anything else ends the run. It is kept on the user row as each lesson is recorded.

The day streak counts days in a row with at least ``DAY_STREAK_MINUTES`` of lessons, a day being
the user's own (their timezone; UTC when unknown). It is read from the lessons when asked for.
"""
from __future__ import annotations

from collections import defaultdict
from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone
from typing import Iterable, Optional
from zoneinfo import ZoneInfo

from sqlmodel import Session, select

from app.models.models import Exercise, Lesson, User

# A day counts for the day streak from this many minutes of lessons.
DAY_STREAK_MINUTES = 10


@dataclass(frozen=True)
class Streaks:
    answer_streak: int
    answer_streak_best: int
    day_streak: int
    day_streak_best: int
    # Today already counts; when False the day streak still stands but ends tonight.
    practiced_today: bool
    minutes_today: int


def counts_as_answer(exercise_type: str) -> bool:
    """Whether a recorded exercise was a question (not a card that was only read)."""
    return "discovery" not in exercise_type and "summary" not in exercise_type


def apply_answers(user: User, results: Iterable[str]) -> None:
    """Carry the user's answer streak through ``results`` (exercise results in the order given)."""
    current = user.answer_streak or 0
    best = user.answer_streak_best or 0
    for result in results:
        current = current + 1 if result == "success" else 0
        best = max(best, current)
    user.answer_streak = current
    user.answer_streak_best = best


def record_lesson_answers(session: Session, user: User, lesson_id: int) -> None:
    """Carry the user's answer streak through a lesson's recorded exercises (flushed, not committed)."""
    rows = session.exec(
        select(Exercise.exercise_type, Exercise.result)
        .where(Exercise.lesson_id == lesson_id)
        .order_by(Exercise.end_time, Exercise.id)  # type: ignore[arg-type]
    ).all()
    apply_answers(user, [result for exercise_type, result in rows if counts_as_answer(exercise_type)])
    session.add(user)


def _zone(user: User) -> ZoneInfo:
    try:
        return ZoneInfo((user.timezone or "UTC").strip())
    except Exception:
        return ZoneInfo("UTC")


def _local_day(moment: datetime, zone: ZoneInfo) -> date:
    aware = moment if moment.tzinfo else moment.replace(tzinfo=timezone.utc)
    return aware.astimezone(zone).date()


def day_streaks(minutes_by_day: dict[date, float], today: date) -> tuple[int, int]:
    """(current, longest) runs of days with enough minutes. The current run may end yesterday:
    today can still be practiced."""
    days = sorted(day for day, minutes in minutes_by_day.items() if minutes >= DAY_STREAK_MINUTES)
    best = run = 0
    previous: Optional[date] = None
    for day in days:
        run = run + 1 if previous is not None and day - previous == timedelta(days=1) else 1
        best = max(best, run)
        previous = day
    if previous is None or today - previous > timedelta(days=1):
        return 0, best
    return run, best


def streaks_for(session: Session, user: User, now: Optional[datetime] = None) -> Streaks:
    """The user's answer and day streaks as of ``now``."""
    zone = _zone(user)
    today = _local_day(now or datetime.now(timezone.utc), zone)
    minutes: dict[date, float] = defaultdict(float)
    lessons = session.exec(
        select(Lesson.start_time, Lesson.end_time).where(Lesson.user_id == user.id)
    ).all()
    for start, end in lessons:
        if start is None or end is None or end <= start:
            continue
        # A lesson belongs to the day it ended on, as in the practice calendar.
        minutes[_local_day(end, zone)] += (end - start).total_seconds() / 60
    current, best = day_streaks(minutes, today)
    return Streaks(
        answer_streak=user.answer_streak or 0,
        answer_streak_best=user.answer_streak_best or 0,
        day_streak=current,
        day_streak_best=best,
        practiced_today=minutes.get(today, 0) >= DAY_STREAK_MINUTES,
        minutes_today=int(minutes.get(today, 0)),
    )
