"""
Notification cron logic: cards-due (9→10 transition) and daily reminder.
Run periodically (e.g. every 15–30 min). When a user's due count crosses from 9 to 10+,
creates in-app notification and optionally sends push. Each 9→10 crossing gets one notification.
  python -m app.crons.jobs.notifications
"""
import logging
import time
from datetime import datetime, timezone, timedelta
from zoneinfo import ZoneInfo

from sqlmodel import Session, select

from app.core.database import engine
from app.models.user import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.services.cards_due_notification_service import (
    build_cards_due_push_message,
    dismiss_stale_cards_due_notifications,
    has_unread_cards_due_notification,
)
from app.services.platform_config import get_cards_due_notify_threshold
from app.services.due_cards_count_service import get_due_cards_count
from app.services.push_service import (
    send_cards_due_push,
    send_daily_reminder_push,
    can_send_daily_reminder_push,
)

_COMMIT_BATCH_SIZE = 50

logger = logging.getLogger(__name__)
DAILY_REMINDER_WINDOW_MINUTES = 15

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
    notified = 0
    scanned = 0
    pending = 0

    def _flush_batch() -> None:
        nonlocal pending
        if pending:
            session.commit()
            pending = 0

    for user in users:
        try:
            scanned += 1
            current = get_due_cards_count(session, user.id)
            dismissed = dismiss_stale_cards_due_notifications(session, user.id, current)
            last = getattr(user, "last_known_due_cards_count", None)

            if last is None:
                user.last_known_due_cards_count = current
                session.add(user)
                pending += 1
                if pending >= _COMMIT_BATCH_SIZE:
                    _flush_batch()
                continue

            threshold = get_cards_due_notify_threshold()
            crossed_threshold = (
                last <= threshold - 1
                and current >= threshold
            )
            if crossed_threshold:
                # Re-check immediately before notifying (user may have reviewed since count query).
                current = get_due_cards_count(session, user.id)
                crossed_threshold = current >= threshold
                if current < threshold:
                    dismiss_stale_cards_due_notifications(session, user.id, current)

            if crossed_threshold:
                # One Settings toggle gates both in-app and push for cards due.
                if getattr(user, "push_cards_due_enabled", False):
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
                    send_cards_due_push(session, user.id, message=message)
                    notified += 1
                    logger.info(
                        "Sent cards-due notification (9→10) to user_id=%s (count=%s, dismissed=%s)",
                        user.id,
                        current,
                        dismissed,
                    )
                user.last_known_due_cards_count = current
                session.add(user)
                pending += 1
            else:
                user.last_known_due_cards_count = current
                session.add(user)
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


def run_daily_reminder_notifications(session: Session) -> int:
    """
    For each user with push_daily_reminder_enabled, send daily reminder in the local
    [target, target+15m) window once per local day. This tolerates small scheduler drift.
    Returns number of users notified.
    """
    started = time.perf_counter()
    notified = 0
    total_users = 0
    sent_user_ids: list[int] = []
    skipped_window_user_ids: list[int] = []
    skipped_already_sent_user_ids: list[int] = []
    skipped_disabled_user_ids: list[int] = []
    skipped_no_token_user_ids: list[int] = []
    skipped_other_user_ids: list[int] = []
    error_user_ids: list[int] = []
    users = session.exec(
        select(User).where(User.push_daily_reminder_enabled == True)  # noqa: E712
    ).all()
    total_users = len(users)
    for user in users:
        try:
            tz = _resolve_user_tz(user.timezone)
            now_local = datetime.now(tz)
            target = int(user.daily_reminder_minutes)
            minutes_now = now_local.hour * 60 + now_local.minute

            # Slot-based dedupe (no schema changes):
            # If we already sent today for this currently configured target window,
            # skip. If user changes to a different future slot on the same day,
            # they can receive another reminder at that new slot.
            last_sent = getattr(user, "last_daily_reminder_sent_at", None)
            if last_sent is not None:
                if last_sent.tzinfo is None:
                    last_sent_utc = last_sent.replace(tzinfo=timezone.utc)
                else:
                    last_sent_utc = last_sent.astimezone(timezone.utc)
                last_local = last_sent_utc.astimezone(tz)
                if last_local.date() == now_local.date():
                    last_local_minutes = last_local.hour * 60 + last_local.minute
                    already_sent_for_current_slot = (
                        last_local_minutes >= target
                        and last_local_minutes < target + DAILY_REMINDER_WINDOW_MINUTES
                    )
                    if already_sent_for_current_slot:
                        skipped_already_sent_user_ids.append(user.id)
                        continue

            # 15-minute window: [target, target+15), same local day.
            in_window = minutes_now >= target and minutes_now < target + DAILY_REMINDER_WINDOW_MINUTES
            if not in_window:
                skipped_window_user_ids.append(user.id)
                continue

            can_send, reason = can_send_daily_reminder_push(session, user.id)
            if not can_send:
                if reason == "user_missing_or_disabled":
                    skipped_disabled_user_ids.append(user.id)
                elif reason == "no_device_tokens":
                    skipped_no_token_user_ids.append(user.id)
                else:
                    skipped_other_user_ids.append(user.id)
                continue

            sent = send_daily_reminder_push(session, user.id)
            if sent:
                user.last_daily_reminder_sent_at = datetime.utcnow()
                session.add(user)
                session.commit()
                notified += 1
                sent_user_ids.append(user.id)
            else:
                skipped_other_user_ids.append(user.id)
                session.rollback()
        except Exception as e:
            error_user_ids.append(user.id)
            logger.warning("Daily reminder failed for user_id=%s: %s", user.id, e)
            session.rollback()
    logger.info(
        "Daily reminder sent: count=%s user_ids=%s",
        len(sent_user_ids),
        sent_user_ids,
    )
    logger.info(
        "Daily reminder skipped_window: count=%s user_ids=%s",
        len(skipped_window_user_ids),
        skipped_window_user_ids,
    )
    logger.info(
        "Daily reminder skipped_already_sent: count=%s user_ids=%s",
        len(skipped_already_sent_user_ids),
        skipped_already_sent_user_ids,
    )
    logger.info(
        "Daily reminder skipped_disabled: count=%s user_ids=%s",
        len(skipped_disabled_user_ids),
        skipped_disabled_user_ids,
    )
    logger.info(
        "Daily reminder skipped_no_token: count=%s user_ids=%s",
        len(skipped_no_token_user_ids),
        skipped_no_token_user_ids,
    )
    logger.info(
        "Daily reminder skipped_other: count=%s user_ids=%s",
        len(skipped_other_user_ids),
        skipped_other_user_ids,
    )
    logger.info(
        "Daily reminder errors: count=%s user_ids=%s",
        len(error_user_ids),
        error_user_ids,
    )
    logger.info(
        "Daily reminder summary: users=%s sent=%s skipped=%s errors=%s duration_s=%.3f",
        total_users,
        len(sent_user_ids),
        (
            len(skipped_window_user_ids)
            + len(skipped_already_sent_user_ids)
            + len(skipped_disabled_user_ids)
            + len(skipped_no_token_user_ids)
            + len(skipped_other_user_ids)
        ),
        len(error_user_ids),
        time.perf_counter() - started,
    )
    return notified


def run_all() -> None:
    """Run both notification jobs. Call from cron or scheduler."""
    with Session(engine) as session:
        run_cards_due_notifications(session)
        run_daily_reminder_notifications(session)


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    run_all()
