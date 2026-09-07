"""
Trophy cron: award leaderboard trophies at end of each week/month/year.

This script is NOT run by FastAPI. It must be run by a scheduler (e.g. system cron
or Railway cron). If nothing runs it, no weekly/monthly/yearly trophies are awarded.

Run from system cron or Railway cron:
  Daily 00:05 UTC (recommended):  python -m app.crons.jobs.trophies
    → Awards week if today is Monday, month if 1st, year if Jan 1.

Or run specific period:
  Monday 00:05 UTC:  python -m app.crons.jobs.trophies --week
  1st 00:05 UTC:     python -m app.crons.jobs.trophies --month
  Jan 1 00:05 UTC:   python -m app.crons.jobs.trophies --year

Backfill from a date:  python -m app.crons.jobs.trophies --since 2025-01-01
  (Backfill mode skips trophy notifications/push for speed.)
Single period backfill: python -m app.crons.jobs.trophies --period-start 2025-02-01 --month

If the cron didn't run (e.g. no trophies for a new week): award the missed week with
  python -m app.crons.jobs.trophies --period-start YYYY-MM-DD --week
where YYYY-MM-DD is the Monday that started that week (e.g. 2025-02-24 for the week ending 2025-03-02).
"""
import os

# Allow running without SECRET_KEY when ENVIRONMENT is unset (e.g. local backfill)
os.environ.setdefault("ENVIRONMENT", "development")

import argparse
import logging
from datetime import datetime, timezone, timedelta

from sqlmodel import Session

from app.core.database import engine
from app.services.admin_cron_run_service.scheduled import set_run_summary
from app.services.user_service import (
    TrophyAwardOptions,
    award_trophies_for_period,
    clear_all_trophies,
    get_period_end,
)

logger = logging.getLogger(__name__)


def _period_start_week(now: datetime) -> datetime:
    """Monday 00:00 UTC of the week that just ended (so previous Monday)."""
    # now is e.g. Monday 00:05; the week that ended is previous Monday -> this Monday
    days_since_monday = now.weekday()
    this_monday = now.replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=days_since_monday)
    return this_monday - timedelta(days=7)


def _period_start_month(now: datetime) -> datetime:
    """1st 00:00 of the month that just ended."""
    first_this_month = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    if first_this_month.month == 1:
        return first_this_month.replace(year=first_this_month.year - 1, month=12)
    return first_this_month.replace(month=first_this_month.month - 1)


def _period_start_year(now: datetime) -> datetime:
    """Jan 1 00:00 of the year that just ended."""
    return now.replace(year=now.year - 1, month=1, day=1, hour=0, minute=0, second=0, microsecond=0)


def run_week(session: Session) -> int:
    """Award trophies for the week that just ended (previous Monday 00:00 -> this Monday 00:00)."""
    now = datetime.now(timezone.utc)
    period_start = _period_start_week(now)
    logger.info("Awarding trophies for week period_start=%s", period_start)
    return award_trophies_for_period(session, "week", period_start)


def run_month(session: Session) -> int:
    """Award trophies for the month that just ended."""
    now = datetime.now(timezone.utc)
    period_start = _period_start_month(now)
    logger.info("Awarding trophies for month period_start=%s", period_start)
    return award_trophies_for_period(session, "month", period_start)


def run_year(session: Session) -> int:
    """Award trophies for the year that just ended."""
    now = datetime.now(timezone.utc)
    period_start = _period_start_year(now)
    logger.info("Awarding trophies for year period_start=%s", period_start)
    return award_trophies_for_period(session, "year", period_start)


def run_all(session: Session) -> None:
    """Run trophy award for all periods that just ended (week if Monday, month if 1st, year if Jan 1)."""
    now = datetime.now(timezone.utc)
    total = 0
    if now.weekday() == 0:  # Monday
        total += run_week(session)
    if now.day == 1:
        total += run_month(session)
    if now.month == 1 and now.day == 1:
        total += run_year(session)
    logger.info("Trophy cron run_all: wrote %s trophy rows", total)
    set_run_summary(
        f"awarded {total} trophy rows" if total else "no period due"
    )


def run_scheduled() -> None:
    """Default scheduled run (calendar-gated week/month/year inside run_all)."""
    with Session(engine) as session:
        run_all(session)


def run_for_period(session: Session, period_type: str, period_start: datetime) -> int:
    """Award trophies for a specific period (for ad-hoc historical backfill)."""
    logger.info("Awarding trophies for %s period_start=%s (ad-hoc)", period_type, period_start)
    return award_trophies_for_period(session, period_type, period_start)


def run_for_period_backfill(session: Session, period_type: str, period_start: datetime) -> int:
    """Award trophies for historical backfill without creating trophy notifications/push."""
    logger.info("Backfill awarding trophies for %s period_start=%s (no notification side effects)", period_type, period_start)
    return award_trophies_for_period(
        session,
        period_type,
        period_start,
        options=TrophyAwardOptions(send_notifications=False, send_push=False),
    )


def _iter_completed_weeks_since(since: datetime, now: datetime):
    """Yield period_start for every completed week with period_end in [since, now]. Week = Monday 00:00 UTC."""
    anchor = (since - timedelta(days=7)).replace(hour=0, minute=0, second=0, microsecond=0)
    days_to_monday = (7 - anchor.weekday()) % 7
    current = anchor + timedelta(days=days_to_monday)
    while current + timedelta(days=7) < since:
        current += timedelta(days=7)
    while current + timedelta(days=7) <= now:
        yield current
        current += timedelta(days=7)


def _iter_completed_months_since(since: datetime, now: datetime):
    """Yield period_start for every completed month with period_end in [since, now]. period_start = 1st of month."""
    if since.month == 1:
        current = datetime(since.year - 1, 12, 1, 0, 0, 0, tzinfo=timezone.utc)
    else:
        current = datetime(since.year, since.month - 1, 1, 0, 0, 0, tzinfo=timezone.utc)
    while get_period_end("month", current) <= now:
        if get_period_end("month", current) >= since:
            yield current
        if current.month == 12:
            current = current.replace(year=current.year + 1, month=1, day=1, hour=0, minute=0, second=0, microsecond=0)
        else:
            current = current.replace(month=current.month + 1, day=1, hour=0, minute=0, second=0, microsecond=0)


def _iter_completed_years_since(since: datetime, now: datetime):
    """Yield period_start for every completed year with period_end in [since, now]. period_start = Jan 1."""
    first_jan = datetime(since.year - 1, 1, 1, 0, 0, 0, tzinfo=timezone.utc)
    current = first_jan
    while get_period_end("year", current) <= now:
        if get_period_end("year", current) >= since:
            yield current
        current = current.replace(year=current.year + 1)


def run_since(session: Session, since: datetime) -> int:
    """Award trophies for every completed week, month, and year with period_end >= since and <= now. Returns total trophy rows written."""
    now = datetime.now(timezone.utc)
    total = 0
    for period_start in _iter_completed_weeks_since(since, now):
        total += run_for_period_backfill(session, "week", period_start)
    for period_start in _iter_completed_months_since(since, now):
        total += run_for_period_backfill(session, "month", period_start)
    for period_start in _iter_completed_years_since(since, now):
        total += run_for_period_backfill(session, "year", period_start)
    logger.info("Trophy backfill since %s: wrote %s trophy rows", since.date(), total)
    return total


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Award leaderboard trophies for closed periods")
    parser.add_argument("--week", action="store_true", help="Award trophies for the week that just ended")
    parser.add_argument("--month", action="store_true", help="Award trophies for the month that just ended")
    parser.add_argument("--year", action="store_true", help="Award trophies for the year that just ended")
    parser.add_argument(
        "--period-start",
        type=str,
        metavar="YYYY-MM-DD",
        help="Use this date as period start (with --week/--month/--year for ad-hoc historical). Week: Monday on or before date; month: 1st of that month; year: Jan 1 of that year.",
    )
    parser.add_argument(
        "--since",
        type=str,
        metavar="YYYY-MM-DD",
        help="Backfill: award trophies for every completed week, month, and year with period end on or after this date up to now.",
    )
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO)
    with Session(engine) as session:
        if args.since:
            try:
                parsed = datetime.strptime(args.since, "%Y-%m-%d")
                since = parsed.replace(tzinfo=timezone.utc, hour=0, minute=0, second=0, microsecond=0)
            except ValueError:
                raise SystemExit("--since must be YYYY-MM-DD")
            clear_all_trophies(session)
            run_since(session, since)
        elif args.period_start:
            try:
                parsed = datetime.strptime(args.period_start, "%Y-%m-%d")
                d = parsed.date()
            except ValueError:
                raise SystemExit("--period-start must be YYYY-MM-DD")
            if args.week:
                # Monday on or before d
                days_since_monday = d.weekday()
                monday = d - timedelta(days=days_since_monday)
                period_start = datetime(monday.year, monday.month, monday.day, 0, 0, 0, tzinfo=timezone.utc)
                run_for_period(session, "week", period_start)
            elif args.month:
                period_start = datetime(d.year, d.month, 1, 0, 0, 0, tzinfo=timezone.utc)
                run_for_period(session, "month", period_start)
            elif args.year:
                period_start = datetime(d.year, 1, 1, 0, 0, 0, tzinfo=timezone.utc)
                run_for_period(session, "year", period_start)
            else:
                raise SystemExit("With --period-start specify one of --week, --month, --year")
        elif args.week:
            run_week(session)
        elif args.month:
            run_month(session)
        elif args.year:
            run_year(session)
        else:
            run_all(session)
