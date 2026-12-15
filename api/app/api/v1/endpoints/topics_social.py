"""Topics social endpoints."""

from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session, select

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.enums import TopicShareStatus
from app.models.models import User
from app.models.user_topic import UserTopic
from app.schemas.topic import TopicResponse
from app.services.topic_service.pack_access import PREMIUM_REQUIRED, is_locked_for
from app.services.topic_service.shared import (
    build_topic_response,
    require_topic,
    user_can_view_topic,
    user_owns_topic,
)

router = APIRouter(prefix="/topics", tags=["topics"])


@router.post("/{topic_id}/like", response_model=TopicResponse)
def toggle_like_topic(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Toggle like status for a topic."""
    topic = require_topic(session, topic_id)
    if not user_can_view_topic(session, topic, current_user):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")

    user_topic = session.exec(
        select(UserTopic).where(UserTopic.user_id == current_user.id, UserTopic.topic_id == topic_id)
    ).first()
    if user_topic:
        user_topic.liked = not user_topic.liked
        session.add(user_topic)
    else:
        session.add(
            UserTopic(
                user_id=current_user.id,
                topic_id=topic_id,
                liked=True,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )

    session.commit()
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)


@router.post("/{topic_id}/subscribe", response_model=TopicResponse)
def toggle_subscribe_topic(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Toggle subscribe status for a topic."""
    topic = require_topic(session, topic_id)
    if user_owns_topic(session, topic_id, current_user.id):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="You cannot follow your own topics")
    if topic.visibility == "private":
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="You cannot follow private topics")

    user_topic = session.exec(
        select(UserTopic).where(UserTopic.user_id == current_user.id, UserTopic.topic_id == topic_id)
    ).first()
    following = not (user_topic and user_topic.subscribed)
    # Premium packs: a free user may stop following one, not start.
    if following and is_locked_for(session, topic, current_user):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=PREMIUM_REQUIRED)
    if user_topic:
        user_topic.subscribed = not user_topic.subscribed
        session.add(user_topic)
    else:
        session.add(
            UserTopic(
                user_id=current_user.id,
                topic_id=topic_id,
                liked=False,
                subscribed=True,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )

    session.commit()
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)
