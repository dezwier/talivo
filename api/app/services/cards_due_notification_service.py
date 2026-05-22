"""
Helpers for cards-due in-app and push notifications.
"""
from sqlmodel import Session, select

from app.models.language import Language
from app.models.user import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.services.lesson_generation_service import get_due_cards_count

CARDS_DUE_NOTIFY_THRESHOLD = 10


def get_learning_language_display_name(session: Session, lang_code: str | None) -> str:
    """Return a human-readable language name for push/in-app copy."""
    code = (lang_code or "").strip().lower()
    if not code:
        return "your language"
    language = session.exec(select(Language).where(Language.code == code)).first()
    return language.name if language else code.upper()


def build_cards_due_push_message(session: Session, user: User, due_count: int) -> str:
    """Build push body mentioning the learning language cards are due in."""
    lang_name = get_learning_language_display_name(session, user.lang_learning)
    return f"{due_count} cards are due for review in {lang_name}"


def has_unread_cards_due_notification(session: Session, user_id: int) -> bool:
    row = session.exec(
        select(UserNotification.id)
        .where(UserNotification.user_id == user_id)
        .where(UserNotification.type == UserNotificationType.CARDS_DUE)
        .where(UserNotification.read == False)  # noqa: E712
    ).first()
    return row is not None


def dismiss_stale_cards_due_notifications(session: Session, user_id: int, due_count: int) -> int:
    """
    Mark unread cards_due notifications as read when the due count drops below the notify threshold.
    Returns the number of rows updated.
    """
    if due_count >= CARDS_DUE_NOTIFY_THRESHOLD:
        return 0

    rows = session.exec(
        select(UserNotification)
        .where(UserNotification.user_id == user_id)
        .where(UserNotification.type == UserNotificationType.CARDS_DUE)
        .where(UserNotification.read == False)  # noqa: E712
    ).all()
    for row in rows:
        row.read = True
        session.add(row)
    return len(rows)


def sync_user_due_cards_state(session: Session, user: User) -> int:
    """
    Refresh last_known_due_cards_count and dismiss stale cards_due notifications.
    Returns the current due count.
    """
    current = get_due_cards_count(session, user.id)
    dismiss_stale_cards_due_notifications(session, user.id, current)
    user.last_known_due_cards_count = current
    session.add(user)
    return current
