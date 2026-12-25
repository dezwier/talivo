"""
Streaks: right answers in a row, and days in a row with enough practice.

The answer streak runs across lessons and across symbols, words and rules: every recorded answer
(not a card that was only read: discoveries and summaries) adds one when it was right at the
first try, and anything else ends the run. It is kept on the user row as each lesson is recorded.

The day streak counts days in a row with at least ``DAY_STREAK_MINUTES`` of lessons, a day being
the user's own (their timezone; UTC when unknown), counted as the practice calendar counts it.
It is read from the lessons when asked for.
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone
from typing import Iterable, Optional

from sqlmodel import Session, select

from app.models.models import Exercise, User
from app.services.user_lemma_stats_service.time import (
    lesson_minutes_by_language_and_day,
    local_day,
    minutes_by_day,
    user_zone,
)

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


def day_streaks(minutes: dict[date, float], today: date) -> tuple[int, int]:
    """(current, longest) runs of days with enough minutes. The current run may end yesterday:
    today can still be practiced."""
    days = sorted(day for day, count in minutes.items() if count >= DAY_STREAK_MINUTES)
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
    """The user's answer and day streaks as of ``now``. A day's minutes are the practice
    calendar's: every lesson, of symbols, words or rules, in any language."""
    today = local_day(now or datetime.now(timezone.utc), user_zone(user))
    minutes = minutes_by_day(lesson_minutes_by_language_and_day(session, user, user_id=user.id))
    current, best = day_streaks(minutes, today)
    return Streaks(
        answer_streak=user.answer_streak or 0,
        answer_streak_best=user.answer_streak_best or 0,
        day_streak=current,
        day_streak_best=best,
        practiced_today=minutes.get(today, 0) >= DAY_STREAK_MINUTES,
        minutes_today=int(minutes.get(today, 0)),
    )
