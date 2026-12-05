"""Friends and blocks on the shared lfd-social (learnfromdata/shared/social/SPEC.md)."""
from __future__ import annotations

from lfd_social import REQUEST_ACCEPTED, REQUEST_RECEIVED, Relationships
from sqlmodel import Session

from app.models.models import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.models.user_user import UserUser

_EVENTS = {
    REQUEST_RECEIVED: UserNotificationType.FRIEND_REQUEST_RECEIVED,
    REQUEST_ACCEPTED: UserNotificationType.FRIEND_REQUEST_ACCEPTED,
}


def _notify(session: Session, recipient: User, actor_id: int, event: str) -> None:
    """In-app notification, if the recipient wants friend notifications."""
    if getattr(recipient, "push_friend_requests_enabled", True):
        session.add(UserNotification(user_id=recipient.id, type=_EVENTS[event], actor_user_id=actor_id, topic_id=None))


def public_users(session: Session, users: list[User]) -> list:
    # Imported here: user_service imports this module for account deletion.
    from app.services.subscription_service import get_subscriber_user_ids
    from app.services.user_service.public_dto import public_user_response

    subscribers = get_subscriber_user_ids(session, [u.id for u in users])
    return [public_user_response(u, is_subscriber=u.id in subscribers) for u in users]


relationships = Relationships(UserUser, User, notify=_notify)
