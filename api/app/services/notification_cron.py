"""
Notification cron logic: cards-due (10+) and daily reminder.
Run periodically (e.g. every 15–30 min for cards due, every hour for daily reminder).
Can be invoked from a system cron or scheduler that runs:
  python -m app.services.notification_cron
"""
import logging
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from sqlmodel import Session, select

from app.core.database import engine
from app.models.user import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.services.lesson_generation_service import get_due_cards_count
from app.services.push_service import send_cards_due_push, send_daily_reminder_push

logger = logging.getLogger(__name__)

# Only send one "cards due" notification per user per this many hours
CARDS_DUE_COOLDOWN_HOURS = 24


def run_cards_due_notifications(session: Session) -> int:
    """
    For each user with push_cards_due_enabled, if due_cards_count >= 10 and cooldown passed,
    send push, create in-app notification, update last_due_notification_sent_at.
    Returns number of users notified.
    """
    now = datetime.utcnow()
    cutoff = now - timedelta(hours=CARDS_DUE_COOLDOWN_HOURS)
    users = session.exec(
        select(User).where(
            User.push_cards_due_enabled == True,  # noqa: E712
            (User.last_due_notification_sent_at.is_(None)) | (User.last_due_notification_sent_at < cutoff),
        )
    ).all()
    notified = 0
    for user in users:
        try:
            count = get_due_cards_count(session, user.id)
            if count < 10:
                continue
            send_cards_due_push(session, user.id)
            session.add(
                UserNotification(
                    user_id=user.id,
                    type=UserNotificationType.CARDS_DUE,
                    topic_id=None,
                    actor_user_id=None,
                )
            )
            user.last_due_notification_sent_at = now
            session.add(user)
            session.commit()
            notified += 1
            logger.info("Sent cards-due notification to user_id=%s (count=%s)", user.id, count)
        except Exception as e:
            logger.warning("Cards-due notification failed for user_id=%s: %s", user.id, e)
            session.rollback()
    return notified


def run_daily_reminder_notifications(session: Session) -> int:
    """
    For each user with push_daily_reminder_enabled, if current time in user's timezone
    matches daily_reminder_minutes (hour and minute), send daily reminder push.
    Returns number of users notified.
    """
    notified = 0
    users = session.exec(
        select(User).where(User.push_daily_reminder_enabled == True)  # noqa: E712
    ).all()
    for user in users:
        try:
            tz_name = user.timezone or "UTC"
            try:
                tz = ZoneInfo(tz_name)
            except Exception:
                tz = ZoneInfo("UTC")
            now_local = datetime.now(tz)
            minutes_now = now_local.hour * 60 + now_local.minute
            target = user.daily_reminder_minutes
            # Send if within the same minute (cron may run every 15–60 min)
            if abs(minutes_now - target) <= 1:
                send_daily_reminder_push(session, user.id)
                notified += 1
                logger.info("Sent daily reminder to user_id=%s", user.id)
        except Exception as e:
            logger.warning("Daily reminder failed for user_id=%s: %s", user.id, e)
    return notified


def run_all() -> None:
    """Run both notification jobs. Call from cron or scheduler."""
    with Session(engine) as session:
        run_cards_due_notifications(session)
        run_daily_reminder_notifications(session)


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    run_all()
