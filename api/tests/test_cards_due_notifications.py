"""Unit tests for cards-due notification helpers."""
from datetime import datetime
from unittest.mock import patch

from factories import bearer, learn_in, make_card, make_user
from sqlmodel import Session

from app.core.database import engine
from app.models.language import Language
from app.models.models import Concept, Lemma
from app.models.user import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.services.notification_service import push
from app.services.notification_service.cards_due import (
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
        user = make_user(session, username="cardsdue1", email="cardsdue1@example.com", lang_learning="it")

        message = build_cards_due_push_message(session, user, 12)
        assert message == "12 cards are due for review in Italian"


def test_dismiss_stale_cards_due_notifications_marks_unread_as_read():
    with Session(engine) as session:
        user = make_user(session, username="cardsdue2", email="cardsdue2@example.com", lang_learning="en")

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
        user = make_user(session, username="cardsdue3", email="cardsdue3@example.com", lang_learning="en")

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


def test_cards_due_cron_skips_users_without_learning_language():
    from app.crons.jobs.notifications import run_cards_due_notifications

    with Session(engine) as session:
        skipped = make_user(session, username="cron_skip_nolang", email="cron_skip_nolang@example.com")
        skipped.lang_learning = ""
        session.add(skipped)
        learning = make_user(session, username="cron_scan_en", email="cron_scan_en@example.com")
        learning.lang_learning = "en"
        session.add(learning)
        session.commit()
        skipped_id = skipped.id
        learning_id = learning.id

        notified = run_cards_due_notifications(session)

        skipped_row = session.get(User, skipped_id)
        learning_row = session.get(User, learning_id)
        assert notified == 0
        assert skipped_row.last_known_due_cards_count is None
        assert learning_row.last_known_due_cards_count == 0



def _due_cards(session: Session, user: User, words: int, sentences: int) -> None:
    learn_in(session, user)
    for kind, count in (("words", words), ("sentences", sentences)):
        for number in range(count):
            card = make_card(session, user_id=user.id, term=f"{kind} {number}", leitner_bin=1,
                             next_review_at=datetime(2020, 1, 1))
            concept = session.get(Concept, session.get(Lemma, card.lemma_id).concept_id)
            concept.kind = kind
            session.add(concept)
    session.commit()


def test_cards_due_push_says_how_many_of_each_kind():
    with Session(engine) as session:
        user = make_user(session)
        _due_cards(session, user, words=1, sentences=2)
        with patch.object(push, "device_tokens") as tokens:
            push.send_cards_due_push(session, user.id)
        sent = tokens.notify.call_args.kwargs
    assert sent["body"].startswith("3 cards are due")
    assert sent["data"] == {"type": "cards_due", "language_code": "en",
                            "due_words_count": "1", "due_sentences_count": "2"}


def test_inbox_says_how_many_cards_of_each_kind_are_due(client):
    threshold = get_cards_due_notify_threshold()
    with Session(engine) as session:
        user = make_user(session)
        _due_cards(session, user, words=0, sentences=threshold)
        for kind in (UserNotificationType.CARDS_DUE, UserNotificationType.BATCH_READY):
            session.add(UserNotification(user_id=user.id, type=kind))
        session.commit()
        headers = bearer(user)

    body = client.get("/api/v1/notifications", headers=headers).json()

    assert body["cards_due_count"] == threshold
    assert {n["type"]: (n["due_words_count"], n["due_sentences_count"]) for n in body["notifications"]} == {
        "cards_due": (0, threshold), "batch_ready": (None, None)}
