"""Friend request lifecycle: send, accept, reject, cancel, and unfriend."""

from datetime import datetime

from sqlmodel import Session

from app.core.exceptions import ConflictError, NotFoundError
from app.models.models import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.models.user_user import UserUser
from app.schemas.user_relationship import UserRelationshipResponse
from app.services.user_relationship_service.queries import (
    get_relationship_row,
    no_relationship_response,
    relationship_pair,
    relationship_response,
    require_target_user,
)

__all__ = [
    "accept_friend_request",
    "cancel_friend_request",
    "reject_friend_request",
    "remove_friend",
    "send_friend_request",
]


def _notify_friend_event(
    session: Session,
    target: User | None,
    target_user_id: int,
    actor_user_id: int,
    notification_type: UserNotificationType,
) -> None:
    """Queue a friend notification, respecting the recipient preference (defaults True)."""
    if target and getattr(target, "push_friend_requests_enabled", True):
        session.add(
            UserNotification(
                user_id=target_user_id,
                type=notification_type,
                actor_user_id=actor_user_id,
                topic_id=None,
            )
        )


def _require_incoming_request(session: Session, current_user_id: int, target_user_id: int) -> UserUser:
    row = get_relationship_row(session, current_user_id, target_user_id)
    if row is None or row.relationship_type != "friend_pending" or row.action_user_id == current_user_id:
        raise NotFoundError("No incoming friend request found")
    return row


def send_friend_request(
    session: Session, current_user_id: int, target_user_id: int
) -> UserRelationshipResponse:
    target = require_target_user(session, current_user_id, target_user_id)
    now = datetime.utcnow()
    row = get_relationship_row(session, current_user_id, target_user_id)
    if row and row.relationship_type == "blocked":
        raise ConflictError("Cannot send friend request while blocked")
    if row is None:
        p1, p2 = relationship_pair(current_user_id, target_user_id)
        row = UserUser(
            user_id1=p1,
            user_id2=p2,
            relationship_type="friend_pending",
            action_user_id=current_user_id,
            created_at=now,
            updated_at=now,
        )
    else:
        row.relationship_type = "friend_pending"
        row.action_user_id = current_user_id
        row.updated_at = now
    session.add(row)
    _notify_friend_event(
        session,
        target,
        target_user_id,
        current_user_id,
        UserNotificationType.FRIEND_REQUEST_RECEIVED,
    )
    session.commit()
    session.refresh(row)
    return relationship_response(target_user_id, row)


def accept_friend_request(
    session: Session, current_user_id: int, target_user_id: int
) -> UserRelationshipResponse:
    target = require_target_user(session, current_user_id, target_user_id)
    row = _require_incoming_request(session, current_user_id, target_user_id)
    row.relationship_type = "friend"
    row.action_user_id = current_user_id
    row.updated_at = datetime.utcnow()
    session.add(row)
    _notify_friend_event(
        session,
        target,
        target_user_id,
        current_user_id,
        UserNotificationType.FRIEND_REQUEST_ACCEPTED,
    )
    session.commit()
    session.refresh(row)
    return relationship_response(target_user_id, row)


def reject_friend_request(
    session: Session, current_user_id: int, target_user_id: int
) -> UserRelationshipResponse:
    require_target_user(session, current_user_id, target_user_id)
    row = _require_incoming_request(session, current_user_id, target_user_id)
    session.delete(row)
    session.commit()
    return no_relationship_response(target_user_id)


def cancel_friend_request(
    session: Session, current_user_id: int, target_user_id: int
) -> UserRelationshipResponse:
    require_target_user(session, current_user_id, target_user_id)
    row = get_relationship_row(session, current_user_id, target_user_id)
    if row is None or row.relationship_type != "friend_pending" or row.action_user_id != current_user_id:
        raise NotFoundError("No outgoing friend request found")
    session.delete(row)
    session.commit()
    return no_relationship_response(target_user_id)


def remove_friend(
    session: Session, current_user_id: int, target_user_id: int
) -> UserRelationshipResponse:
    require_target_user(session, current_user_id, target_user_id)
    row = get_relationship_row(session, current_user_id, target_user_id)
    if row is None or row.relationship_type != "friend":
        raise NotFoundError("No friendship found")
    session.delete(row)
    session.commit()
    return no_relationship_response(target_user_id)
