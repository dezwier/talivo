"""
Trophy queries and the periodic awarding routine.

The awarding routine is idempotent (upsert-only; never deletes or revokes),
so it is safe to re-run for the same period. Notification + push side effects
are captured in :class:`TrophyAwardOptions` so callers can disable them for
historical backfills (replaces the old pair of boolean flags).
"""
from __future__ import annotations

import logging
from collections import defaultdict
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Dict, List, Tuple

from sqlalchemy import update
from sqlmodel import Session, delete, select

from app.models.models import Trophy, User, UserNotification
from app.models.user_notification import UserNotificationType
from app.services.notification_service.push import send_trophy_awarded_push

from .leaderboard import (
    get_graduated_leaderboard_data_by_language,
    get_learning_leaderboard_data_by_language,
)

logger = logging.getLogger(__name__)

_PERIOD_ORDER = {"year": 0, "month": 1, "week": 2}
_CATEGORY_ORDER = {"graduate": 0, "learn": 1}
# The subjects a trophy is won in, in the order the app shows them.
SUBJECTS = ("symbols", "words", "phrases", "rules")
_SUBJECT_ORDER = {subject: i for i, subject in enumerate(SUBJECTS)}


@dataclass(frozen=True)
class TrophyAwardOptions:
    """Side-effect toggles for :func:`award_trophies_for_period`.

    Defaults preserve historical behavior (notify + push). Set both to ``False``
    for backfill runs.
    """

    send_notifications: bool = True
    send_push: bool = True


# Sentinel used so the default options object is created lazily once and
# `is` identity tests still work for callers passing ``None``.
_DEFAULT_OPTIONS = TrophyAwardOptions()


def get_trophies_for_user(session: Session, user_id: int) -> List[Trophy]:
    """User's trophies, sorted by period (year/month/week), subject, category, then date desc."""
    rows = session.exec(select(Trophy).where(Trophy.user_id == user_id)).all()
    rows.sort(
        key=lambda t: (
            _PERIOD_ORDER.get(t.period_type, 99),
            _SUBJECT_ORDER.get(t.subject, 99),
            _CATEGORY_ORDER.get(t.category, 99),
            -(
                t.period_start.timestamp()
                if t.period_start.tzinfo
                else t.period_start.replace(tzinfo=timezone.utc).timestamp()
            ),
        )
    )
    return list(rows)


def clear_all_trophies(session: Session) -> None:
    """Delete all trophies + reset every user's trophy_*_count to 0.

    Use before an ad-hoc backfill. Also removes notifications referencing
    trophies (FK from ``user_notification.trophy_id`` to ``trophy.id``).
    """
    session.exec(delete(UserNotification).where(UserNotification.trophy_id.isnot(None)))
    session.exec(delete(Trophy))
    session.exec(
        update(User).values(
            trophy_write_count=0, trophy_learn_count=0, trophy_graduate_count=0
        )
    )
    session.commit()
    logger.info("Cleared all trophies and reset user trophy counts")


def get_period_end(period_type: str, period_start: datetime) -> datetime:
    """Exclusive end datetime for a period (week/month/year)."""
    if period_type == "week":
        return period_start + timedelta(days=7)
    if period_type == "month":
        if period_start.month == 12:
            return period_start.replace(year=period_start.year + 1, month=1, day=1)
        return period_start.replace(month=period_start.month + 1, day=1)
    if period_type == "year":
        return period_start.replace(year=period_start.year + 1, month=1, day=1)
    raise ValueError(f"Unknown period_type: {period_type}")


def award_trophies_for_period(
    session: Session,
    period_type: str,
    period_start: datetime,
    send_notifications: bool = True,
    send_push: bool = True,
    *,
    options: TrophyAwardOptions | None = None,
) -> int:
    """Award trophies (top 3 per subject, category and language) for ``[period_start, ...)``.

    All users (free and premium) can earn trophies. Idempotent: upsert-only.
    Returns the number of trophy rows written.

    For backward compatibility the legacy boolean parameters
    ``send_notifications`` / ``send_push`` are still accepted; new callers
    should pass an ``options`` :class:`TrophyAwardOptions` instead. When
    ``options`` is supplied it wins.
    """
    if options is None:
        options = TrophyAwardOptions(
            send_notifications=send_notifications, send_push=send_push
        )

    period_end = get_period_end(period_type, period_start)
    categories = []
    for subject in SUBJECTS:
        categories.append((
            subject,
            "learn",
            get_learning_leaderboard_data_by_language(session, subject, period_start, period_end),
        ))
        categories.append((
            subject,
            "graduate",
            get_graduated_leaderboard_data_by_language(session, subject, period_start, period_end),
        ))
    user_ids: set[int] = set()
    for _, _, data in categories:
        for uid, _, count in data:
            if count > 0:
                user_ids.add(uid)
    if not user_ids:
        return 0
    users = {
        u.id: u
        for u in session.exec(select(User).where(User.id.in_(user_ids))).all()
    }
    written = 0
    for subject, category, data in categories:
        rows = [
            (uid, lang_code, count)
            for uid, lang_code, count in data
            if uid in users and count > 0 and lang_code
        ]

        # Group by ranking language and award top 3 per language bucket.
        by_lang: Dict[str, List[Tuple[int, int]]] = defaultdict(list)
        for uid, lang_code, count in rows:
            by_lang[lang_code].append((uid, count))
        for lang_code, lang_rows in by_lang.items():
            lang_rows.sort(key=lambda x: x[1], reverse=True)
            top3 = lang_rows[:3]
            user_ids_in_lang = [user_id for user_id, _ in top3]
            existing_rows = session.exec(
                select(Trophy).where(
                    Trophy.user_id.in_(user_ids_in_lang),  # type: ignore[attr-defined]
                    Trophy.subject == subject,
                    Trophy.category == category,
                    Trophy.period_type == period_type,
                    Trophy.period_start == period_start,
                    Trophy.language_code == lang_code,
                )
            ).all()
            existing_by_user = {t.user_id: t for t in existing_rows}
            for rank, (user_id, _) in enumerate(top3, start=1):
                user = users[user_id]
                existing = existing_by_user.get(user_id)
                if existing:
                    existing.rank = rank
                    session.add(existing)
                else:
                    trophy = Trophy(
                        user_id=user_id,
                        subject=subject,
                        category=category,
                        period_type=period_type,
                        period_start=period_start,
                        rank=rank,
                        language_code=lang_code,
                    )
                    session.add(trophy)
                    trophy_pref_on = bool(
                        getattr(user, "push_trophy_enabled", True)
                    )
                    notify_in_app = options.send_notifications and trophy_pref_on
                    notify_push = options.send_push and trophy_pref_on
                    if notify_in_app or notify_push:
                        # so trophy.id is set for notification/push payload
                        session.flush()
                    if notify_in_app:
                        session.add(
                            UserNotification(
                                user_id=user_id,
                                type=UserNotificationType.TROPHY_AWARDED,
                                trophy_id=trophy.id,
                            )
                        )
                    if category == "learn":
                        user.trophy_learn_count += 1
                    elif category == "graduate":
                        user.trophy_graduate_count += 1
                    session.add(user)
                    if notify_push:
                        send_trophy_awarded_push(
                            session, user_id, trophy.id, category, period_type, subject
                        )
                written += 1
    session.commit()
    return written
