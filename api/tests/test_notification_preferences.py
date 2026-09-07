"""Settings toggles gate both in-app and push notification types."""
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.user import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.services.notification_service.preference import (
    filter_notifications_by_prefs,
    user_allows_notification_type,
)
from app.services.notification_service.push import send_topic_sharing_notification


def test_user_allows_notification_type_maps_settings():
    user = User(
        username="prefs1",
        email="prefs1@example.com",
        password="hash",
        push_cards_due_enabled=False,
        push_trophy_enabled=True,
        push_sharing_enabled=False,
        push_friend_requests_enabled=True,
    )
    assert not user_allows_notification_type(user, UserNotificationType.CARDS_DUE)
    assert user_allows_notification_type(user, UserNotificationType.TROPHY_AWARDED)
    assert not user_allows_notification_type(
        user, UserNotificationType.TOPIC_SHARE_REQUEST_RECEIVED
    )
    assert user_allows_notification_type(
        user, UserNotificationType.FRIEND_REQUEST_RECEIVED
    )


def test_filter_notifications_by_prefs_hides_disabled_types():
    user = User(
        username="prefs2",
        email="prefs2@example.com",
        password="hash",
        push_cards_due_enabled=False,
        push_sharing_enabled=True,
    )
    rows = [
        UserNotification(user_id=1, type=UserNotificationType.CARDS_DUE),
        UserNotification(user_id=1, type=UserNotificationType.TOPIC_SHARED),
    ]
    filtered = filter_notifications_by_prefs(user, rows)
    assert [n.type for n in filtered] == [UserNotificationType.TOPIC_SHARED]


def test_get_notifications_omits_disabled_cards_due(
    client: TestClient, test_user
):
    user, headers = test_user
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        assert db_user is not None
        db_user.push_cards_due_enabled = False
        session.add(db_user)
        session.add(
            UserNotification(
                user_id=user.id,
                type=UserNotificationType.CARDS_DUE,
            )
        )
        session.add(
            UserNotification(
                user_id=user.id,
                type=UserNotificationType.FRIEND_REQUEST_RECEIVED,
                actor_user_id=user.id,
            )
        )
        session.commit()

    response = client.get("/api/v1/notifications", headers=headers)
    assert response.status_code == 200
    types = [n["type"] for n in response.json()["notifications"]]
    assert UserNotificationType.CARDS_DUE not in types
    assert UserNotificationType.FRIEND_REQUEST_RECEIVED in types


def test_send_topic_sharing_skips_in_app_when_sharing_disabled(test_user):
    user, _ = test_user
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        assert db_user is not None
        db_user.push_sharing_enabled = False
        session.add(db_user)
        session.commit()

        send_topic_sharing_notification(
            session,
            recipient_user_id=user.id,
            notification_type=UserNotificationType.TOPIC_SHARED,
            topic_id=1,
            actor_user_id=user.id,
            title="Shared",
            body="Someone shared a topic",
            data_type="topic_shared",
        )

        rows = session.exec(
            select(UserNotification).where(
                UserNotification.user_id == user.id,
                UserNotification.type == UserNotificationType.TOPIC_SHARED,
            )
        ).all()
        assert rows == []
