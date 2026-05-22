"""Unit tests for cards-due notification helpers."""
from datetime import datetime

from sqlmodel import Session

from app.core.database import engine
from app.models.language import Language
from app.models.user import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.services.cards_due_notification_service import (
    build_cards_due_push_message,
    dismiss_stale_cards_due_notifications,
    get_learning_language_display_name,
    has_unread_cards_due_notification,
)
from app.services.platform_config import get_cards_due_notify_threshold


def test_get_learning_language_display_name_uses_language_table():
    with Session(engine) as session:
        session.add(Language(code="fr", name="French"))
        session.commit()
        assert get_learning_language_display_name(session, "fr") == "French"


def test_build_cards_due_push_message_includes_language():
    with Session(engine) as session:
        session.add(Language(code="it", name="Italian"))
        user = User(
            username="cardsdue1",
            email="cardsdue1@example.com",
            password="hash",
            lang_native="en",
            lang_learning="it",
        )
        session.add(user)
        session.commit()
        session.refresh(user)

        message = build_cards_due_push_message(session, user, 12)
        assert message == "12 cards are due for review in Italian"


def test_dismiss_stale_cards_due_notifications_marks_unread_as_read():
    with Session(engine) as session:
        user = User(
            username="cardsdue2",
            email="cardsdue2@example.com",
            password="hash",
            lang_native="en",
            lang_learning="en",
        )
        session.add(user)
        session.commit()
        session.refresh(user)

        notification = UserNotification(
            user_id=user.id,
            type=UserNotificationType.CARDS_DUE,
            read=False,
            created_at=datetime.utcnow(),
        )
        session.add(notification)
        session.commit()

        threshold = get_cards_due_notify_threshold()
        dismissed = dismiss_stale_cards_due_notifications(
            session,
            user.id,
            threshold - 1,
        )
        session.commit()

        assert dismissed == 1
        session.refresh(notification)
        assert notification.read is True
        assert has_unread_cards_due_notification(session, user.id) is False


def test_dismiss_stale_cards_due_notifications_keeps_active_notifications():
    with Session(engine) as session:
        user = User(
            username="cardsdue3",
            email="cardsdue3@example.com",
            password="hash",
            lang_native="en",
            lang_learning="en",
        )
        session.add(user)
        session.commit()
        session.refresh(user)

        notification = UserNotification(
            user_id=user.id,
            type=UserNotificationType.CARDS_DUE,
            read=False,
            created_at=datetime.utcnow(),
        )
        session.add(notification)
        session.commit()

        dismissed = dismiss_stale_cards_due_notifications(
            session,
            user.id,
            get_cards_due_notify_threshold(),
        )
        session.commit()

        assert dismissed == 0
        session.refresh(notification)
        assert notification.read is False
