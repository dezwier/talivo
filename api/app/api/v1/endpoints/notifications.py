"""
User notifications endpoint (topic followed, topic shared).
"""
from fastapi import APIRouter, Depends, status, HTTPException
from sqlmodel import Session, select
from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.models.topic import Topic
from app.models.concept import Concept
from app.schemas.notification import UserNotificationResponse, UserNotificationsResponse
from app.services.lesson_generation_service import get_due_cards_count

router = APIRouter(prefix="/notifications", tags=["notifications"])


@router.get("", response_model=UserNotificationsResponse)
async def get_notifications(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """List current user's notifications. Includes live cards_due_count for in-app display."""
    notifications = session.exec(
        select(UserNotification)
        .where(UserNotification.user_id == current_user.id)
        .order_by(UserNotification.created_at.desc())  # type: ignore[attr-defined]
    ).all()

    result = []
    for n in notifications:
        topic = session.get(Topic, n.topic_id) if n.topic_id is not None else None
        actor = session.get(User, n.actor_user_id) if n.actor_user_id is not None else None
        concept = session.get(Concept, n.concept_id) if getattr(n, "concept_id", None) is not None else None
        result.append(
            UserNotificationResponse(
                id=n.id,
                type=n.type,
                topic_id=n.topic_id,
                topic_name=topic.name if topic else "",
                actor_user_id=n.actor_user_id,
                actor_username=actor.username if actor else "",
                concept_id=getattr(n, "concept_id", None),
                concept_term=concept.term if concept else "",
                read=n.read,
                created_at=n.created_at,
            )
        )
    cards_due_count = get_due_cards_count(session, current_user.id)
    return UserNotificationsResponse(notifications=result, cards_due_count=cards_due_count)


@router.patch("/{notification_id}/read")
async def mark_notification_read(
    notification_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Mark a notification as read."""
    notification = session.get(UserNotification, notification_id)
    if not notification:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Notification not found",
        )
    if notification.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Not your notification",
        )
    notification.read = True
    session.add(notification)
    session.commit()
    return {"ok": True}
