"""
User notifications endpoint (topic followed, topic shared).
"""
from fastapi import APIRouter, Depends, status, HTTPException
from sqlmodel import Session, select
from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.services.cards_due_notification_service import (
    dismiss_stale_cards_due_notifications,
    sync_user_due_cards_state,
)
from app.services.platform_config import get_cards_due_notify_threshold
from app.services.notification_enrichment_service import notifications_to_response
from app.services.notification_preference_service import filter_notifications_by_prefs
from app.schemas.common import OkResponse
from app.schemas.notification import UserNotificationsResponse
router = APIRouter(prefix="/notifications", tags=["notifications"])


@router.get("", response_model=UserNotificationsResponse)
async def get_notifications(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """List current user's notifications. Read-only; cards_due rows are created by cron, not here.

    Settings toggles gate both push and in-app: disabled types are omitted here.
    """
    cards_due_count = current_user.last_known_due_cards_count
    if cards_due_count is None:
        cards_due_count = sync_user_due_cards_state(session, current_user)
    else:
        dismiss_stale_cards_due_notifications(session, current_user.id, cards_due_count)
    session.commit()

    notifications = session.exec(
        select(UserNotification)
        .where(UserNotification.user_id == current_user.id)
        .order_by(UserNotification.created_at.desc())  # type: ignore[attr-defined]
    ).all()

    if cards_due_count < get_cards_due_notify_threshold():
        notifications = [
            n for n in notifications if n.type != UserNotificationType.CARDS_DUE
        ]

    notifications = filter_notifications_by_prefs(current_user, notifications)

    result = notifications_to_response(session, notifications)
    return UserNotificationsResponse(notifications=result, cards_due_count=cards_due_count)


@router.patch("/{notification_id}/read", response_model=OkResponse)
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
    return OkResponse()
