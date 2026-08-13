"""Map Settings notification toggles to in-app + push delivery.

Each user preference controls both channels: when off, do not create in-app
rows for that type, do not send push, and hide existing rows of that type in
GET /notifications (and badge counts).
"""
from __future__ import annotations

from typing import Iterable, List, Sequence

from app.models.user import User
from app.models.user_notification import UserNotification, UserNotificationType

_SHARING_TYPES = frozenset(
    {
        UserNotificationType.TOPIC_FOLLOWED,
        UserNotificationType.TOPIC_SHARED,
        UserNotificationType.TOPIC_SHARE_REQUEST_RECEIVED,
        UserNotificationType.TOPIC_SHARE_REQUEST_ACCEPTED,
        UserNotificationType.TOPIC_SHARE_REQUEST_DECLINED,
        UserNotificationType.TOPIC_SHARE_REQUEST_CANCELLED,
        UserNotificationType.TOPIC_SHARE_REQUEST_ROLE_CO_OWNER,
        UserNotificationType.TOPIC_SHARE_REQUEST_ROLE_VIEWER,
    }
)

_FRIEND_TYPES = frozenset(
    {
        UserNotificationType.FRIEND_REQUEST_RECEIVED,
        UserNotificationType.FRIEND_REQUEST_ACCEPTED,
    }
)

_CARD_CREATION_TYPES = frozenset(
    {
        UserNotificationType.CARD_READY,
        UserNotificationType.CARD_EDIT,
        UserNotificationType.BATCH_READY,
    }
)


def user_allows_notification_type(user: User, notification_type: str) -> bool:
    """Return whether ``user`` wants this notification type (in-app and push)."""
    if notification_type == UserNotificationType.CARDS_DUE:
        return bool(getattr(user, "push_cards_due_enabled", True))
    if notification_type == UserNotificationType.TROPHY_AWARDED:
        return bool(getattr(user, "push_trophy_enabled", True))
    if notification_type in _SHARING_TYPES:
        return bool(getattr(user, "push_sharing_enabled", True))
    if notification_type in _FRIEND_TYPES:
        return bool(getattr(user, "push_friend_requests_enabled", True))
    if notification_type in _CARD_CREATION_TYPES:
        return bool(getattr(user, "push_card_creation_enabled", True))
    return True


def filter_notifications_by_prefs(
    user: User, notifications: Sequence[UserNotification]
) -> List[UserNotification]:
    """Drop notifications whose type the user has disabled in Settings."""
    return [n for n in notifications if user_allows_notification_type(user, n.type)]


def count_unread_allowed(
    user: User, notifications: Iterable[UserNotification]
) -> int:
    """Count unread notifications that Settings still allow."""
    return sum(
        1
        for n in notifications
        if not n.read and user_allows_notification_type(user, n.type)
    )
