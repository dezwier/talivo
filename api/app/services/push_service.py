"""
Push notification service (FCM). Sends to user device tokens when configured.
If Firebase Admin is not configured or credentials are missing, sends are no-ops.
"""
import logging
from datetime import datetime, timedelta
from typing import List, Optional

from sqlmodel import Session, select

logger = logging.getLogger(__name__)

# Lazy init of Firebase app (once)
_firebase_app = None


def _get_firebase_app():
    """Return Firebase app if credentials are available, else None."""
    global _firebase_app
    if _firebase_app is not None:
        return _firebase_app
    try:
        import firebase_admin
        from firebase_admin import credentials
        if not firebase_admin._apps:
            # Use default credentials (GOOGLE_APPLICATION_CREDENTIALS env or default)
            cred = credentials.ApplicationDefault()
            _firebase_app = firebase_admin.initialize_app(cred)
        else:
            _firebase_app = firebase_admin.get_app()
        return _firebase_app
    except Exception as e:
        _firebase_app = False  # Mark as tried so we don't log repeatedly
        logger.debug("Firebase Admin not available for push: %s", e)
        return None


def get_device_tokens(session: Session, user_id: int) -> List[str]:
    """Return list of FCM tokens for the user."""
    from app.models.user_device_token import UserDeviceToken
    rows = session.exec(
        select(UserDeviceToken.token).where(UserDeviceToken.user_id == user_id)
    ).all()
    return list(rows) if rows else []


def _get_unread_notification_badge_count(session: Session, user_id: int) -> int:
    """
    Count unread in-app notifications for icon badge usage.
    Daily reminder is push-only and is therefore not part of this count.
    """
    from app.models.user_notification import UserNotification
    rows = session.exec(
        select(UserNotification.id)
        .where(UserNotification.user_id == user_id)
        .where(UserNotification.read == False)  # noqa: E712
    ).all()
    return len(rows)


def send_push_to_tokens(
    tokens: List[str],
    title: str,
    body: str,
    data: Optional[dict] = None,
    badge_count: Optional[int] = None,
) -> List[str]:
    """
    Send FCM notification to the given tokens.
    Returns list of token strings that failed (invalid/unregistered) so caller can remove them.
    """
    app = _get_firebase_app()
    if not app or not tokens:
        return []
    try:
        from firebase_admin import messaging
        invalid_tokens = []
        for token in tokens:
            try:
                apns_config = None
                android_config = None
                if badge_count is not None:
                    apns_config = messaging.APNSConfig(
                        payload=messaging.APNSPayload(
                            aps=messaging.Aps(
                                badge=badge_count,
                                sound="default",
                            )
                        )
                    )
                    android_config = messaging.AndroidConfig(
                        notification=messaging.AndroidNotification(
                            notification_count=badge_count,
                        )
                    )
                msg = messaging.Message(
                    notification=messaging.Notification(title=title, body=body),
                    data=data or {},
                    token=token,
                    apns=apns_config,
                    android=android_config,
                )
                message_id = messaging.send(msg)
                logger.info(
                    "FCM send ok token=%s... message_id=%s payload_type=%s",
                    token[:20],
                    message_id,
                    (data or {}).get("type"),
                )
            except messaging.UnregisteredError:
                logger.warning("FCM token unregistered token=%s...", token[:20])
                invalid_tokens.append(token)
            except Exception as e:
                logger.warning("FCM send failed for token %s...: %s", token[:20], e)
                if "not found" in str(e).lower() or "unregistered" in str(e).lower():
                    invalid_tokens.append(token)
        return invalid_tokens
    except Exception as e:
        logger.warning("FCM send failed: %s", e)
        return []


def remove_tokens(session: Session, tokens: List[str]) -> None:
    """Remove device tokens from the database (e.g. after FCM reports invalid)."""
    if not tokens:
        return
    from app.models.user_device_token import UserDeviceToken
    for token in tokens:
        row = session.exec(select(UserDeviceToken).where(UserDeviceToken.token == token)).first()
        if row:
            session.delete(row)
    session.commit()


# Skip creating a second card_ready for the same concept within this many minutes.
CARD_READY_DEDUPE_MINUTES = 15
CARD_EDIT_DEDUPE_MINUTES = 15
BATCH_READY_DEDUPE_MINUTES = 15


def send_card_ready_push(session: Session, concept_id: int, term: str) -> None:
    """
    If the concept owner has "card creation" push enabled, send a push and always create an in-app
    notification so the user sees it when opening the app (push when closed/background, in-app when open).
    At most one card_ready per (user, concept) per CARD_READY_DEDUPE_MINUTES to avoid duplicates.
    """
    from app.models.concept import Concept
    from app.models.user import User
    from app.models.user_notification import UserNotification, UserNotificationType

    concept = session.get(Concept, concept_id)
    if not concept:
        return
    user = session.get(User, concept.user_id)
    if not user:
        return

    cutoff = datetime.utcnow() - timedelta(minutes=CARD_READY_DEDUPE_MINUTES)
    existing = session.exec(
        select(UserNotification)
        .where(UserNotification.user_id == user.id)
        .where(UserNotification.type == UserNotificationType.CARD_READY)
        .where(UserNotification.concept_id == concept_id)
        .where(UserNotification.created_at >= cutoff)
    ).first()
    if existing:
        return

    # Always create in-app notification so user sees it when opening/resuming the app
    session.add(
        UserNotification(
            user_id=user.id,
            type=UserNotificationType.CARD_READY,
            concept_id=concept_id,
        )
    )
    session.commit()

    # Send push if user has the preference and device tokens
    if not getattr(user, "push_card_creation_enabled", False):
        return
    tokens = get_device_tokens(session, user.id)
    if not tokens:
        return
    title = "Talivo"
    body = f"Your card '{term}' is ready"
    badge_count = _get_unread_notification_badge_count(session, user.id)
    invalid = send_push_to_tokens(
        tokens,
        title=title,
        body=body,
        data={"type": "card_ready", "concept_id": str(concept_id)},
        badge_count=badge_count,
    )
    if invalid:
        remove_tokens(session, invalid)


def send_card_edit_push(session: Session, concept_id: int, term: str) -> None:
    """
    When an edit completes: create an in-app card_edit notification and optionally send push.
    At most one card_edit per (user, concept) per CARD_EDIT_DEDUPE_MINUTES.

    Lemma regeneration also triggers send_card_ready_push; we remove that redundant
    card_ready for the same concept so the user only sees the edit notification.
    """
    from app.models.concept import Concept
    from app.models.user import User
    from app.models.user_notification import UserNotification, UserNotificationType

    concept = session.get(Concept, concept_id)
    if not concept:
        return
    user = session.get(User, concept.user_id)
    if not user:
        return

    # Drop card_ready from the same edit session (lemma job fires ready, then client calls ensure-card-edit).
    ready_cutoff = datetime.utcnow() - timedelta(minutes=CARD_READY_DEDUPE_MINUTES)
    redundant_ready = session.exec(
        select(UserNotification)
        .where(UserNotification.user_id == user.id)
        .where(UserNotification.type == UserNotificationType.CARD_READY)
        .where(UserNotification.concept_id == concept_id)
        .where(UserNotification.created_at >= ready_cutoff)
    ).all()
    for row in redundant_ready:
        session.delete(row)
    if redundant_ready:
        session.commit()

    cutoff = datetime.utcnow() - timedelta(minutes=CARD_EDIT_DEDUPE_MINUTES)
    existing = session.exec(
        select(UserNotification)
        .where(UserNotification.user_id == user.id)
        .where(UserNotification.type == UserNotificationType.CARD_EDIT)
        .where(UserNotification.concept_id == concept_id)
        .where(UserNotification.created_at >= cutoff)
    ).first()
    if existing:
        return

    session.add(
        UserNotification(
            user_id=user.id,
            type=UserNotificationType.CARD_EDIT,
            concept_id=concept_id,
        )
    )
    session.commit()

    if not getattr(user, "push_card_creation_enabled", False):
        return
    tokens = get_device_tokens(session, user.id)
    if not tokens:
        return
    title = "Talivo"
    body = f"Your card '{term}' has been updated"
    badge_count = _get_unread_notification_badge_count(session, user.id)
    invalid = send_push_to_tokens(
        tokens,
        title=title,
        body=body,
        data={"type": "card_edit", "concept_id": str(concept_id)},
        badge_count=badge_count,
    )
    if invalid:
        remove_tokens(session, invalid)


def send_batch_ready_push(session: Session, user_id: int, count: int) -> None:
    """
    When a generate-batch completes (all concepts in the batch done): create one in-app
    batch_ready notification and optionally send push. At most one batch_ready per user
    per BATCH_READY_DEDUPE_MINUTES.
    """
    from app.models.user import User
    from app.models.user_notification import UserNotification, UserNotificationType

    user = session.get(User, user_id)
    if not user:
        return

    cutoff = datetime.utcnow() - timedelta(minutes=BATCH_READY_DEDUPE_MINUTES)
    existing = session.exec(
        select(UserNotification)
        .where(UserNotification.user_id == user_id)
        .where(UserNotification.type == UserNotificationType.BATCH_READY)
        .where(UserNotification.created_at >= cutoff)
    ).first()
    if existing:
        return

    session.add(
        UserNotification(
            user_id=user_id,
            type=UserNotificationType.BATCH_READY,
            topic_id=None,
            actor_user_id=None,
            concept_id=None,
            batch_count=count,
        )
    )
    session.commit()

    if not getattr(user, "push_card_creation_enabled", False):
        return
    tokens = get_device_tokens(session, user_id)
    if not tokens:
        return
    title = "Talivo"
    body = f"Your batch of {count} card{'s' if count != 1 else ''} is ready"
    badge_count = _get_unread_notification_badge_count(session, user_id)
    invalid = send_push_to_tokens(
        tokens,
        title=title,
        body=body,
        data={"type": "batch_ready", "count": str(count)},
        badge_count=badge_count,
    )
    if invalid:
        remove_tokens(session, invalid)


def send_cards_due_push(session: Session, user_id: int, message: str = "A review is waiting for you!") -> None:
    """Send push to user for cards due (if they have the preference and tokens)."""
    from app.models.user import User
    user = session.get(User, user_id)
    if not user or not getattr(user, "push_cards_due_enabled", False):
        return
    tokens = get_device_tokens(session, user_id)
    if not tokens:
        return
    badge_count = _get_unread_notification_badge_count(session, user_id)
    invalid = send_push_to_tokens(
        tokens,
        title="Talivo",
        body=message,
        data={"type": "cards_due"},
        badge_count=badge_count,
    )
    if invalid:
        remove_tokens(session, invalid)


def send_daily_reminder_push(session: Session, user_id: int) -> bool:
    """Send daily reminder push: 'Get your daily dose of language learning!'. Returns True when attempted."""
    from app.models.user import User
    user = session.get(User, user_id)
    if not user or not getattr(user, "push_daily_reminder_enabled", False):
        logger.info("Daily reminder skip user_id=%s: disabled or missing user", user_id)
        return False
    tokens = get_device_tokens(session, user_id)
    if not tokens:
        logger.info("Daily reminder skip user_id=%s: no device tokens", user_id)
        return False
    invalid = send_push_to_tokens(
        tokens,
        title="Talivo",
        body="Get your daily dose of language learning!",
        data={"type": "daily_reminder"},
    )
    if invalid:
        remove_tokens(session, invalid)
    return True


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
    tokens = get_device_tokens(session, user_id)
    if not tokens:
        return False, "no_device_tokens"
    return True, "ok"


def send_trophy_awarded_push(
    session: Session,
    user_id: int,
    trophy_id: int,
    category: str,
    period_type: str,
) -> None:
    """Send push when user earns a trophy (if they have push_trophy_enabled)."""
    from app.models.user import User
    user = session.get(User, user_id)
    if not user or not getattr(user, "push_trophy_enabled", False):
        return
    tokens = get_device_tokens(session, user_id)
    if not tokens:
        return
    category_label = category.capitalize() if category else "Trophy"
    period_label = period_type.capitalize() if period_type else ""
    body = f"You earned a trophy! ({category_label}, {period_label})" if period_label else f"You earned a trophy! ({category_label})"
    badge_count = _get_unread_notification_badge_count(session, user_id)
    invalid = send_push_to_tokens(
        tokens,
        title="Talivo",
        body=body,
        data={"type": "trophy_awarded", "trophy_id": str(trophy_id)},
        badge_count=badge_count,
    )
    if invalid:
        remove_tokens(session, invalid)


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
    """Create in-app sharing notification and optionally send push (per user setting)."""
    from app.models.user import User
    from app.models.user_notification import UserNotification

    recipient = session.get(User, recipient_user_id)
    if not recipient:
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

    if not getattr(recipient, "push_sharing_enabled", False):
        return
    tokens = get_device_tokens(session, recipient_user_id)
    if not tokens:
        return
    badge_count = _get_unread_notification_badge_count(session, recipient_user_id)
    data: dict = {"type": data_type, "topic_id": str(topic_id)}
    if actor_user_id is not None:
        data["actor_user_id"] = str(actor_user_id)
    if actor_username:
        data["actor_username"] = actor_username
    invalid = send_push_to_tokens(
        tokens,
        title=title,
        body=body,
        data=data,
        badge_count=badge_count,
    )
    if invalid:
        remove_tokens(session, invalid)
