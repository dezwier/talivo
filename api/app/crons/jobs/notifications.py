"""
Notification cron logic: cards-due (9→10 transition) and daily reminder.
Run periodically (e.g. every 15–30 min). When a user's due count crosses from 9 to 10+,
creates in-app notification and optionally sends push. Each 9→10 crossing gets one notification.
  python -m app.crons.jobs.notifications
"""
import logging
import time
from collections import Counter
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

from sqlmodel import Session, select

from app.core.database import engine
from app.crons.summary import set_run_summary
from app.models.user import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.services.notification_service.cards_due import (
    build_cards_due_push_message,
    dismiss_stale_cards_due_notifications,
    has_unread_cards_due_notification,
)
from app.services.notification_service.due_cards_count import get_due_cards_counts_batch
from app.services.notification_service.push import (
    can_send_daily_reminder_push,
    send_cards_due_push,
    send_daily_reminder_push,
)
from app.services.platform_config import get_cards_due_notify_threshold

_COMMIT_BATCH_SIZE = 50

logger = logging.getLogger(__name__)
# How late a reminder may still go out after its local time (a missed tick, downtime).
REMINDER_CATCH_UP = timedelta(hours=2)

def _resolve_user_tz(tz_name: str | None):
    """Resolve user timezone from IANA name or offset:MINUTES; fallback UTC."""
    raw = (tz_name or "").strip()
    if not raw:
        return timezone.utc
    if raw.startswith("offset:"):
        try:
            minutes = int(raw.split(":", 1)[1])
            return timezone(timedelta(minutes=minutes))
        except Exception:
            return timezone.utc
    try:
        return ZoneInfo(raw)
    except Exception:
        return timezone.utc


def run_cards_due_notifications(session: Session) -> int:
    """
    For each user with a learning language: detect 9→10 due-cards transition.
    When last_known_due_cards_count was 9 and current count >= 10 and
    push_cards_due_enabled: create in-app notification, send push, and set
    last_known_due_cards_count = current. When the setting is off, only update
    the last-known count (no in-app row, no push).
    Returns number of users notified.
    """
    started = time.perf_counter()
    users = session.exec(
        select(User).where(
            User.lang_learning.isnot(None),  # type: ignore[union-attr]
            User.lang_learning != "",
        )
    ).all()
    due_counts = get_due_cards_counts_batch(session)
    notified = 0
    scanned = 0
    pending = 0

    def _flush_batch() -> None:
        nonlocal pending
        if pending:
            session.commit()
            pending = 0

    threshold = get_cards_due_notify_threshold()
    for user in users:
        try:
            scanned += 1
            current = due_counts.get(user.id, 0)
            dismissed = dismiss_stale_cards_due_notifications(session, user.id, current)
            last = user.last_known_due_cards_count
            user.last_known_due_cards_count = current
            session.add(user)
            # Crossing the threshold (9 -> 10 by default); one Settings toggle gates in-app and push.
            if last is not None and last < threshold <= current and user.push_cards_due_enabled:
                if not has_unread_cards_due_notification(session, user.id):
                    session.add(
                        UserNotification(
                            user_id=user.id,
                            type=UserNotificationType.CARDS_DUE,
                            topic_id=None,
                            actor_user_id=None,
                        )
                    )
                message = build_cards_due_push_message(session, user, current)
                # Commit before sending: a rollback later in the batch must not undo the new count
                # and so resend this push every tick (at most once beats at least once here).
                session.commit()
                pending = 0
                send_cards_due_push(session, user.id, message=message)
                notified += 1
                logger.info(
                    "Sent cards-due notification to user_id=%s (count=%s, dismissed=%s)",
                    user.id,
                    current,
                    dismissed,
                )
                continue
            pending += 1
            if pending >= _COMMIT_BATCH_SIZE:
                _flush_batch()
        except Exception as e:
            logger.warning("Cards-due notification failed for user_id=%s: %s", user.id, e)
            session.rollback()
            pending = 0
    _flush_batch()
    logger.info(
        "Cards-due notifications: scanned=%s notified=%s duration_s=%.3f",
        scanned,
        notified,
        time.perf_counter() - started,
    )
    return notified


def _reminder_due(now_local: datetime, target_minutes: int, last_sent_utc: datetime | None) -> bool:
    """The latest local occurrence of the reminder time is at most REMINDER_CATCH_UP ago and no
    reminder went out since. A tick missed by downtime or a deploy is caught up on the next one;
    a slot moved later the same day gets its own reminder."""
    slot = now_local.replace(hour=target_minutes // 60, minute=target_minutes % 60, second=0, microsecond=0)
    if slot > now_local:
        slot -= timedelta(days=1)
    if now_local - slot >= REMINDER_CATCH_UP:
        return False
    return last_sent_utc is None or last_sent_utc.replace(tzinfo=last_sent_utc.tzinfo or timezone.utc) < slot


def run_daily_reminder_notifications(session: Session) -> int:
    """Send each user with daily reminders on their reminder once a day, at their local time
    (see _reminder_due). Returns the number sent."""
    started = time.perf_counter()
    outcomes: Counter[str] = Counter()
    sent_user_ids: list[int] = []
    error_user_ids: list[int] = []
    users = session.exec(
        select(User).where(User.push_daily_reminder_enabled == True)  # noqa: E712
    ).all()
    for user in users:
        try:
            now_local = datetime.now(_resolve_user_tz(user.timezone))
            if not _reminder_due(now_local, int(user.daily_reminder_minutes), user.last_daily_reminder_sent_at):
                outcomes["not_due"] += 1
                continue
            can_send, reason = can_send_daily_reminder_push(session, user.id)
            if not can_send:
                outcomes[reason or "other"] += 1
                continue
            # Recorded before sending: a failure later cannot resend it next tick.
            user.last_daily_reminder_sent_at = datetime.utcnow()
            session.add(user)
            session.commit()
            if send_daily_reminder_push(session, user.id):
                sent_user_ids.append(user.id)
            else:
                outcomes["send_failed"] += 1
        except Exception as e:
            error_user_ids.append(user.id)
            logger.warning("Daily reminder failed for user_id=%s: %s", user.id, e)
            session.rollback()
    logger.info(
        "Daily reminder: users=%s sent=%s %s errors=%s duration_s=%.3f sent_ids=%s error_ids=%s",
        len(users),
        len(sent_user_ids),
        dict(outcomes),
        len(error_user_ids),
        time.perf_counter() - started,
        sent_user_ids,
        error_user_ids,
    )
    return len(sent_user_ids)


def run_all() -> None:
    """Run both notification jobs. Call from cron or scheduler."""
    with Session(engine) as session:
        cards = run_cards_due_notifications(session)
        daily = run_daily_reminder_notifications(session)
    set_run_summary(f"cards-due notified={cards} · daily sent={daily}")


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    run_all()
