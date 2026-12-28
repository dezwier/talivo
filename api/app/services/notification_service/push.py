"""
Talivo's push notifications: what to send and to whom. Device tokens and FCM are the
shared lfd-notifications (learnfromdata/shared/notifications); nothing is sent when Firebase is not configured.
"""
import logging
from typing import Optional

from lfd_notifications import DeviceTokens
from sqlmodel import Session, select

from app.models.enums import CardKind
from app.models.user_device_token import UserDeviceToken

logger = logging.getLogger(__name__)

device_tokens = DeviceTokens(UserDeviceToken)


def _get_unread_notification_badge_count(session: Session, user_id: int) -> int:
    """
    Count unread in-app notifications for icon badge usage.
    Daily reminder is push-only and is therefore not part of this count.
    Respects Settings toggles (same prefs as push / in-app delivery).
    """
    from app.models.user import User
    from app.models.user_notification import UserNotification
    from app.services.notification_service.preference import count_unread_allowed

    user = session.get(User, user_id)
    if not user:
        return 0
    rows = session.exec(
        select(UserNotification)
        .where(UserNotification.user_id == user_id)
        .where(UserNotification.read == False)  # noqa: E712
    ).all()
    return count_unread_allowed(user, rows)


def send_cards_due_push(session: Session, user_id: int, message: str | None = None) -> None:
    """Send push to user for cards due (if they have the preference and tokens)."""
    from app.models.user import User
    from app.services.notification_service.cards_due import build_cards_due_push_message
    from app.services.notification_service.due_cards_count import get_due_cards_by_kind

    user = session.get(User, user_id)
    if not user or not getattr(user, "push_cards_due_enabled", False):
        return
    if not device_tokens.for_user(session, user_id):
        return
    due = get_due_cards_by_kind(session, user_id)
    device_tokens.notify(
        session,
        user_id,
        title="Talivo",
        body=message or build_cards_due_push_message(session, user, sum(due.values())),
        data={
            "type": "cards_due",
            "language_code": (user.lang_learning or "").lower(),
            # The app opens the subject that has due cards.
            "due_words_count": str(due[CardKind.WORDS]),
            "due_sentences_count": str(due[CardKind.SENTENCES]),
        },
        badge=_get_unread_notification_badge_count(session, user_id),
    )


def send_daily_reminder_push(session: Session, user_id: int) -> bool:
    """Send daily reminder push: 'Get your daily dose of language learning!'. Returns True when attempted."""
    from app.models.user import User
    user = session.get(User, user_id)
    if not user or not getattr(user, "push_daily_reminder_enabled", False):
        logger.info("Daily reminder skip user_id=%s: disabled or missing user", user_id)
        return False
    sent = device_tokens.notify(
        session,
        user_id,
        title="Talivo",
        body="Get your daily dose of language learning!",
        data={"type": "daily_reminder"},
    )
    if not sent:
        logger.info("Daily reminder skip user_id=%s: no device tokens", user_id)
    return sent


def can_send_daily_reminder_push(session: Session, user_id: int) -> tuple[bool, str]:
    """
    Check if daily reminder push can be sent for user and return reason.
    Reasons:
      - ok
      - user_missing_or_disabled
      - no_device_tokens
    """
    from app.models.user import User

    user = session.get(User, user_id)
    if not user or not getattr(user, "push_daily_reminder_enabled", False):
        return False, "user_missing_or_disabled"
    if not device_tokens.for_user(session, user_id):
        return False, "no_device_tokens"
    return True, "ok"


def send_trophy_awarded_push(
    session: Session,
    user_id: int,
    trophy_id: int,
    category: str,
    period_type: str,
    subject: str = "words",
) -> None:
    """Send push when user earns a trophy (if they have push_trophy_enabled)."""
    from app.models.user import User
    user = session.get(User, user_id)
    if not user or not getattr(user, "push_trophy_enabled", False):
        return
    if not device_tokens.for_user(session, user_id):
        return
    category_label = category.capitalize() if category else "Trophy"
    if category and subject:
        category_label = f"{category_label} {subject}"  # "Learn symbols", "Graduate rules"
    period_label = period_type.capitalize() if period_type else ""
    body = f"You earned a trophy! ({category_label}, {period_label})" if period_label else f"You earned a trophy! ({category_label})"
    device_tokens.notify(
        session,
        user_id,
        title="Talivo",
        body=body,
        data={"type": "trophy_awarded", "trophy_id": str(trophy_id)},
        badge=_get_unread_notification_badge_count(session, user_id),
    )


def send_flashcard_export_push(session: Session, export, *, ready: bool) -> bool:
    """The export the user asked for is ready (or failed): a row in the in-app inbox (the bell)
    and a push. Sent whatever the notification toggles say: the user is waiting for it.
    Tapping either opens the export in the app. Returns True when a push was attempted."""
    from app.models.user_notification import UserNotification, UserNotificationType

    cards = export.printed_count or export.card_count
    session.add(
        UserNotification(
            user_id=export.user_id,
            type=UserNotificationType.FLASHCARD_EXPORT_READY if ready else UserNotificationType.FLASHCARD_EXPORT_FAILED,
            flashcard_export_id=str(export.id),
            batch_count=cards,
        )
    )
    session.commit()
    if not device_tokens.for_user(session, export.user_id):
        return False
    if ready:
        body = f"Your {cards} flashcards are ready. Tap to open the PDF."
    else:
        body = "Your flashcard export could not be made. Tap to try again."
    return bool(
        device_tokens.notify(
            session,
            export.user_id,
            title="Talivo",
            body=body,
            data={
                "type": "flashcard_export_ready" if ready else "flashcard_export_failed",
                "export_id": str(export.id),
            },
            badge=_get_unread_notification_badge_count(session, export.user_id),
        )
    )


def send_topic_sharing_notification(
    session: Session,
    *,
    recipient_user_id: int,
    notification_type: str,
    topic_id: int,
    actor_user_id: Optional[int],
    title: str,
    body: str,
    data_type: str,
    actor_username: Optional[str] = None,
) -> None:
    """Create in-app sharing notification and send push when the sharing setting is on.

    One Settings toggle gates both channels.
    """
    from app.models.user import User
    from app.models.user_notification import UserNotification

    recipient = session.get(User, recipient_user_id)
    if not recipient:
        return
    if not getattr(recipient, "push_sharing_enabled", False):
        return

    session.add(
        UserNotification(
            user_id=recipient_user_id,
            type=notification_type,
            topic_id=topic_id,
            actor_user_id=actor_user_id,
        )
    )
    session.commit()

    if not device_tokens.for_user(session, recipient_user_id):
        return
    data: dict = {"type": data_type, "topic_id": str(topic_id)}
    if actor_user_id is not None:
        data["actor_user_id"] = str(actor_user_id)
    if actor_username:
        data["actor_username"] = actor_username
    device_tokens.notify(
        session,
        recipient_user_id,
        title=title,
        body=body,
        data=data,
        badge=_get_unread_notification_badge_count(session, recipient_user_id),
    )
