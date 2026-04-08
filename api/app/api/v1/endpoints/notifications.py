"""
User notifications endpoint (topic followed, topic shared).
"""
from fastapi import APIRouter, Depends, status, HTTPException, Body
from sqlmodel import Session, select
from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.models.user_notification import UserNotification, UserNotificationType
from app.models.topic import Topic
from app.models.concept import Concept
from app.models.trophy import Trophy
from app.schemas.notification import UserNotificationResponse, UserNotificationsResponse
from app.services.lesson_generation_service import get_due_cards_count
from app.services.push_service import send_card_ready_push, send_card_edit_push, send_batch_ready_push
from app.services.concept_service import user_can_edit_concept

router = APIRouter(prefix="/notifications", tags=["notifications"])


def _notifications_to_response(session: Session, notifications: list) -> list:
    result = []
    for n in notifications:
        topic = session.get(Topic, n.topic_id) if n.topic_id is not None else None
        actor = session.get(User, n.actor_user_id) if n.actor_user_id is not None else None
        concept = session.get(Concept, n.concept_id) if getattr(n, "concept_id", None) is not None else None
        trophy_id = getattr(n, "trophy_id", None)
        trophy = session.get(Trophy, trophy_id) if trophy_id is not None else None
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
                concept_id=getattr(n, "concept_id", None),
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
    """List current user's notifications. Includes live cards_due_count for in-app display.
    All in-app types use created_at as the displayed time for consistency across platforms.
    When cards_due_count >= 10 and no cards_due notification exists yet, creates one so the UI can show when it occurred."""
    cards_due_count = get_due_cards_count(session, current_user.id)
    notifications = session.exec(
        select(UserNotification)
        .where(UserNotification.user_id == current_user.id)
        .order_by(UserNotification.created_at.desc())  # type: ignore[attr-defined]
    ).all()

    has_cards_due = any(n.type == UserNotificationType.CARDS_DUE for n in notifications)
    if cards_due_count >= 10 and not has_cards_due:
        session.add(
            UserNotification(
                user_id=current_user.id,
                type=UserNotificationType.CARDS_DUE,
                topic_id=None,
                actor_user_id=None,
            )
        )
        user = session.get(User, current_user.id)
        if user is not None:
            user.last_known_due_cards_count = cards_due_count
            session.add(user)
        session.commit()
        notifications = session.exec(
            select(UserNotification)
            .where(UserNotification.user_id == current_user.id)
            .order_by(UserNotification.created_at.desc())  # type: ignore[attr-defined]
        ).all()

    result = _notifications_to_response(session, notifications)
    return UserNotificationsResponse(notifications=result, cards_due_count=cards_due_count)


@router.post("/ensure-card-ready")
async def ensure_card_ready_notification(
    concept_id: int = Body(..., embed=True),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Ensure a card_ready in-app notification exists for this concept (after creation when jobs complete). Creates one if none in dedupe window."""
    concept = session.get(Concept, concept_id)
    if not concept:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Concept not found")
    if not user_can_edit_concept(session, concept_id, current_user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not your concept")
    term = (concept.term or "").strip() or "Card"
    send_card_ready_push(session, concept_id, term)
    return {"ok": True}


@router.post("/ensure-card-edit")
async def ensure_card_edit_notification(
    concept_id: int = Body(..., embed=True),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Ensure a card_edit in-app notification exists for this concept (after edit when lemma jobs complete). Creates one if none in dedupe window."""
    concept = session.get(Concept, concept_id)
    if not concept:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Concept not found")
    if not user_can_edit_concept(session, concept_id, current_user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not your concept")
    term = (concept.term or "").strip() or "Card"
    send_card_edit_push(session, concept_id, term)
    return {"ok": True}


@router.post("/ensure-batch-ready")
async def ensure_batch_ready_notification(
    count: int = Body(..., embed=True),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Ensure a batch_ready in-app notification exists (when dictionary generate-batch has completed for all concepts). Creates one if none in dedupe window."""
    if count < 1:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="count must be at least 1")
    send_batch_ready_push(session, current_user.id, count)
    return {"ok": True}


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
