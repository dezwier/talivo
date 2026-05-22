"""
User notifications endpoint (topic followed, topic shared).
"""
from fastapi import APIRouter, Depends, status, HTTPException
from sqlmodel import Session, select
from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.services.cards_due_notification_service import dismiss_stale_cards_due_notifications
from app.services.platform_config import get_cards_due_notify_threshold
from app.services.lesson_generation_service import get_due_cards_count
from app.models.topic import Topic
from app.models.concept import Concept
from app.models.trophy import Trophy
from app.schemas.common import OkResponse
from app.schemas.notification import UserNotificationResponse, UserNotificationsResponse
router = APIRouter(prefix="/notifications", tags=["notifications"])


def _notifications_to_response(session: Session, notifications: list) -> list:
    if not notifications:
        return []

    topic_ids = {n.topic_id for n in notifications if n.topic_id is not None}
    actor_ids = {n.actor_user_id for n in notifications if n.actor_user_id is not None}
    concept_ids = {
        getattr(n, "concept_id", None)
        for n in notifications
        if getattr(n, "concept_id", None) is not None
    }
    trophy_ids = {
        getattr(n, "trophy_id", None)
        for n in notifications
        if getattr(n, "trophy_id", None) is not None
    }

    topics: dict[int, Topic] = {}
    if topic_ids:
        rows = session.exec(select(Topic).where(Topic.id.in_(topic_ids))).all()
        topics = {t.id: t for t in rows if t.id is not None}

    actors: dict[int, User] = {}
    if actor_ids:
        rows = session.exec(select(User).where(User.id.in_(actor_ids))).all()
        actors = {u.id: u for u in rows if u.id is not None}

    concepts: dict[int, Concept] = {}
    if concept_ids:
        rows = session.exec(select(Concept).where(Concept.id.in_(concept_ids))).all()
        concepts = {c.id: c for c in rows if c.id is not None}

    trophies: dict[int, Trophy] = {}
    if trophy_ids:
        rows = session.exec(select(Trophy).where(Trophy.id.in_(trophy_ids))).all()
        trophies = {t.id: t for t in rows if t.id is not None}

    result = []
    for n in notifications:
        topic = topics.get(n.topic_id) if n.topic_id is not None else None
        actor = actors.get(n.actor_user_id) if n.actor_user_id is not None else None
        concept_id = getattr(n, "concept_id", None)
        concept = concepts.get(concept_id) if concept_id is not None else None
        trophy_id = getattr(n, "trophy_id", None)
        trophy = trophies.get(trophy_id) if trophy_id is not None else None
        trophy_category = trophy.category if trophy else None
        trophy_period_type = trophy.period_type if trophy else None
        trophy_language_code = trophy.language_code if trophy else None
        trophy_period_start = trophy.period_start.isoformat() if trophy and trophy.period_start else None
        result.append(
            UserNotificationResponse(
                id=n.id,
                type=n.type,
                topic_id=n.topic_id,
                topic_name=topic.name if topic else "",
                actor_user_id=n.actor_user_id,
                actor_username=actor.username if actor else "",
                title=(getattr(n, "title", None) or ""),
                body=(getattr(n, "body", None) or ""),
                concept_id=concept_id,
                concept_term=concept.term if concept else "",
                batch_count=getattr(n, "batch_count", None),
                trophy_id=trophy_id,
                trophy_category=trophy_category,
                trophy_period_type=trophy_period_type,
                trophy_language_code=trophy_language_code,
                trophy_period_start=trophy_period_start,
                read=n.read,
                created_at=n.created_at,
            )
        )
    return result


@router.get("", response_model=UserNotificationsResponse)
async def get_notifications(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """List current user's notifications. Read-only; cards_due rows are created by cron, not here."""
    cards_due_count = get_due_cards_count(session, current_user.id)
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

    result = _notifications_to_response(session, notifications)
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
