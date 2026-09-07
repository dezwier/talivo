"""Private-topic share request lifecycle.

Sharing is admin-only and limited to private topics. A share lives on the
recipient's ``UserTopic`` row: ``share_status`` tracks the request state and
``owner`` records whether the recipient was invited as co-owner or viewer.
"""

from datetime import datetime

from sqlmodel import Session, select

from app.core.exceptions import AuthorizationError, NotFoundError, ValidationError
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import Topic, User
from app.models.user_notification import UserNotification, UserNotificationType
from app.models.user_topic import UserTopic
from app.schemas.topic import ShareTopicRequest, TopicResponse, TopicShareDecisionResponse
from app.services.notification_service.push import send_topic_sharing_notification
from app.services.topic_service.shared import (
    build_topic_response,
    is_accepted_share,
    require_first_topic_owner,
    require_topic,
    user_is_first_owner,
)

__all__ = [
    "accept_topic_share",
    "cancel_share_request",
    "decline_topic_share",
    "leave_shared_topic",
    "share_topic",
    "unshare_topic",
]


def _require_sharing_admin(current_user: User, detail: str) -> None:
    if not getattr(current_user, "is_admin", False):
        raise AuthorizationError(detail)


def _require_private_topic(topic: Topic, detail: str) -> None:
    if topic.visibility != TopicVisibility.PRIVATE:
        raise ValidationError(detail)


def _get_user_topic(session: Session, topic_id: int, user_id: int) -> UserTopic | None:
    return session.exec(
        select(UserTopic).where(
            UserTopic.topic_id == topic_id, UserTopic.user_id == user_id
        )
    ).first()


def _require_pending_share(user_topic: UserTopic | None, detail: str) -> UserTopic:
    if not user_topic or user_topic.share_status != TopicShareStatus.PENDING.value:
        raise NotFoundError(detail)
    return user_topic


def _mark_revoked(user_topic: UserTopic, *, responded_at: datetime | None = None) -> None:
    user_topic.shared = False
    user_topic.owner = False
    user_topic.share_status = TopicShareStatus.CANCELLED.value
    if responded_at is not None:
        user_topic.share_responded_at = responded_at


def share_topic(
    session: Session,
    current_user: User,
    topic_id: int,
    request: ShareTopicRequest,
) -> TopicResponse:
    """Create or refresh a pending share request for a private topic."""
    _require_sharing_admin(current_user, "Only admins can share topics")
    topic = require_topic(session, topic_id)
    require_first_topic_owner(
        session,
        topic_id,
        current_user.id,
        detail="Only the topic owner can share a topic",
    )
    _require_private_topic(topic, "Only private topics can be shared")
    target_user = session.get(User, request.target_user_id)
    if not target_user:
        raise NotFoundError("Target user not found")
    if request.target_user_id == current_user.id:
        raise ValidationError("Cannot share topic with yourself")

    user_topic = _get_user_topic(session, topic_id, request.target_user_id)
    now = datetime.utcnow()
    if not user_topic:
        user_topic = UserTopic(
            user_id=request.target_user_id,
            topic_id=topic_id,
            liked=False,
            subscribed=False,
            shared=False,
            owner=request.is_co_owner,
            share_status=TopicShareStatus.PENDING.value,
            share_requested_by_user_id=current_user.id,
            share_requested_at=now,
            share_responded_at=None,
        )
        session.add(user_topic)
    elif is_accepted_share(user_topic):
        # Already accepted: this is a role change, not a new request.
        role_changed = bool(user_topic.owner) != bool(request.is_co_owner)
        user_topic.owner = request.is_co_owner
        user_topic.shared = True
        user_topic.share_status = TopicShareStatus.ACCEPTED.value
        session.add(user_topic)
        session.commit()
        if role_changed:
            promoted_to_co_owner = bool(request.is_co_owner)
            role_type = (
                UserNotificationType.TOPIC_SHARE_REQUEST_ROLE_CO_OWNER
                if promoted_to_co_owner
                else UserNotificationType.TOPIC_SHARE_REQUEST_ROLE_VIEWER
            )
            send_topic_sharing_notification(
                session,
                recipient_user_id=request.target_user_id,
                notification_type=role_type,
                topic_id=topic_id,
                actor_user_id=current_user.id,
                title=(
                    f"{current_user.username} made you a co-owner of a topic island"
                    if promoted_to_co_owner
                    else f"{current_user.username} made you a viewer of a topic island"
                ),
                body=topic.name,
                data_type=role_type,
                actor_username=current_user.username,
            )
        session.refresh(topic)
        return build_topic_response(topic, session, current_user)
    else:
        user_topic.shared = False
        user_topic.owner = request.is_co_owner
        user_topic.share_status = TopicShareStatus.PENDING.value
        user_topic.share_requested_by_user_id = current_user.id
        user_topic.share_requested_at = now
        user_topic.share_responded_at = None
        session.add(user_topic)

    session.commit()
    send_topic_sharing_notification(
        session,
        recipient_user_id=request.target_user_id,
        notification_type=UserNotificationType.TOPIC_SHARE_REQUEST_RECEIVED,
        topic_id=topic_id,
        actor_user_id=current_user.id,
        title=f"{current_user.username} shared a topic island with you",
        body=topic.name,
        data_type=UserNotificationType.TOPIC_SHARE_REQUEST_RECEIVED,
        actor_username=current_user.username,
    )
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)


def unshare_topic(
    session: Session,
    current_user: User,
    topic_id: int,
    user_id: int,
) -> TopicResponse:
    """Revoke accepted sharing for a user."""
    _require_sharing_admin(current_user, "Only admins can manage topic sharing")
    topic = require_topic(session, topic_id)
    require_first_topic_owner(
        session,
        topic_id,
        current_user.id,
        detail="Only the topic owner can unshare",
    )
    _require_private_topic(topic, "Only private topics can be unshared")
    user_topic = _get_user_topic(session, topic_id, user_id)
    if not user_topic:
        raise NotFoundError("Topic is not shared with this user")

    _mark_revoked(user_topic)
    session.add(user_topic)
    session.commit()
    send_topic_sharing_notification(
        session,
        recipient_user_id=user_id,
        notification_type=UserNotificationType.TOPIC_SHARE_REQUEST_CANCELLED,
        topic_id=topic_id,
        actor_user_id=current_user.id,
        title=f"{current_user.username} removed your access to a topic island",
        body=topic.name,
        data_type=UserNotificationType.TOPIC_SHARE_REQUEST_CANCELLED,
        actor_username=current_user.username,
    )
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)


def cancel_share_request(
    session: Session,
    current_user: User,
    topic_id: int,
    user_id: int,
) -> TopicResponse:
    """Cancel a pending share request (sender only)."""
    _require_sharing_admin(current_user, "Only admins can manage topic sharing")
    topic = require_topic(session, topic_id)
    require_first_topic_owner(
        session,
        topic_id,
        current_user.id,
        detail="Only the topic owner can cancel requests",
    )
    _require_private_topic(topic, "Only private topics can be shared")
    user_topic = _require_pending_share(
        _get_user_topic(session, topic_id, user_id),
        "No pending request for this user",
    )

    _mark_revoked(user_topic, responded_at=datetime.utcnow())
    session.add(user_topic)
    session.commit()

    # Withdraw the recipient's inbox entry along with the request.
    request_notifications = session.exec(
        select(UserNotification).where(
            UserNotification.user_id == user_id,
            UserNotification.type == UserNotificationType.TOPIC_SHARE_REQUEST_RECEIVED,
            UserNotification.topic_id == topic_id,
            UserNotification.actor_user_id == current_user.id,
        )
    ).all()
    for notification in request_notifications:
        session.delete(notification)
    if request_notifications:
        session.commit()

    session.refresh(topic)
    return build_topic_response(topic, session, current_user)


def accept_topic_share(
    session: Session,
    current_user: User,
    topic_id: int,
) -> TopicShareDecisionResponse:
    """Accept an incoming topic share request."""
    topic = require_topic(session, topic_id)
    user_topic = _require_pending_share(
        _get_user_topic(session, topic_id, current_user.id),
        "No pending share request found",
    )

    requester_id = user_topic.share_requested_by_user_id
    granted_owner = bool(user_topic.owner)
    user_topic.shared = True
    user_topic.share_status = TopicShareStatus.ACCEPTED.value
    user_topic.share_responded_at = datetime.utcnow()
    session.add(user_topic)
    session.commit()

    if requester_id is not None:
        send_topic_sharing_notification(
            session,
            recipient_user_id=requester_id,
            notification_type=UserNotificationType.TOPIC_SHARE_REQUEST_ACCEPTED,
            topic_id=topic_id,
            actor_user_id=current_user.id,
            title=f"Accepted · {current_user.username}",
            body=f"{current_user.username} accepted your sharing request for topic island “{topic.name}”.",
            data_type=UserNotificationType.TOPIC_SHARE_REQUEST_ACCEPTED,
            actor_username=current_user.username,
        )
    session.refresh(topic)
    return TopicShareDecisionResponse(
        topic=build_topic_response(topic, session, current_user),
        is_co_owner=granted_owner,
    )


def decline_topic_share(
    session: Session,
    current_user: User,
    topic_id: int,
) -> TopicResponse:
    """Decline an incoming topic share request."""
    topic = require_topic(session, topic_id)
    user_topic = _require_pending_share(
        _get_user_topic(session, topic_id, current_user.id),
        "No pending share request found",
    )

    requester_id = user_topic.share_requested_by_user_id
    user_topic.shared = False
    user_topic.owner = False
    user_topic.share_status = TopicShareStatus.DECLINED.value
    user_topic.share_responded_at = datetime.utcnow()
    session.add(user_topic)
    session.commit()
    if requester_id is not None:
        send_topic_sharing_notification(
            session,
            recipient_user_id=requester_id,
            notification_type=UserNotificationType.TOPIC_SHARE_REQUEST_DECLINED,
            topic_id=topic_id,
            actor_user_id=current_user.id,
            title=f"Declined · {current_user.username}",
            body=f"{current_user.username} declined your sharing request for topic island “{topic.name}”.",
            data_type=UserNotificationType.TOPIC_SHARE_REQUEST_DECLINED,
            actor_username=current_user.username,
        )
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)


def leave_shared_topic(
    session: Session,
    current_user: User,
    topic_id: int,
) -> TopicResponse:
    """Recipient stops having a private topic shared with them."""
    topic = require_topic(session, topic_id)
    _require_private_topic(topic, "Only privately shared topics can be left this way")
    if user_is_first_owner(session, topic_id, current_user.id):
        raise ValidationError("Topic owners should manage sharing from topic settings")

    user_topic = _get_user_topic(session, topic_id, current_user.id)
    if not user_topic or not is_accepted_share(user_topic):
        raise NotFoundError("This topic is not shared with you")

    _mark_revoked(user_topic)
    session.add(user_topic)
    session.commit()
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)
