"""
Notification cron logic: cards-due (9→10 transition) and daily reminder.
Run periodically (e.g. every 15–30 min). When a user's due count crosses from 9 to 10+,
creates in-app notification and optionally sends push. Each 9→10 crossing gets one notification.
  python -m app.services.notification_cron
"""
import logging
from datetime import datetime
from zoneinfo import ZoneInfo

from sqlmodel import Session, select

from app.core.database import engine
from app.models.user import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.services.lesson_generation_service import get_due_cards_count
from app.services.push_service import send_cards_due_push, send_daily_reminder_push

logger = logging.getLogger(__name__)


def run_cards_due_notifications(session: Session) -> int:
    """
    For each user with a learning language: detect 9→10 due-cards transition.
    When last_known_due_cards_count was 9 and current count >= 10: create in-app notification,
    send push if push_cards_due_enabled, and set last_known_due_cards_count = current.
    Returns number of users notified.
    """
    users = session.exec(select(User)).all()
    notified = 0
    for user in users:
        try:
            current = get_due_cards_count(session, user.id)
            last = getattr(user, "last_known_due_cards_count", None)

            if last is None:
                user.last_known_due_cards_count = current
                session.add(user)
                session.commit()
                continue

            if last is not None and last <= 9 and current >= 10:
                session.add(
                    UserNotification(
                        user_id=user.id,
                        type=UserNotificationType.CARDS_DUE,
                        topic_id=None,
                        actor_user_id=None,
                    )
                )
                if getattr(user, "push_cards_due_enabled", False):
                    send_cards_due_push(session, user.id)
                user.last_known_due_cards_count = current
                session.add(user)
                session.commit()
                notified += 1
                logger.info(
                    "Sent cards-due notification (9→10) to user_id=%s (count=%s)",
                    user.id,
                    current,
                )
            else:
                user.last_known_due_cards_count = current
                session.add(user)
                session.commit()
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
