"""Topics sharing endpoints."""

from fastapi import APIRouter, Depends
from sqlmodel import Session

from app.core.analytics import analytics
from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.topic import ShareTopicRequest, TopicResponse, TopicShareDecisionResponse
from app.services.topic_service import sharing

router = APIRouter(prefix="/topics", tags=["topics"])


@router.post("/{topic_id}/share", response_model=TopicResponse)
async def share_topic(
    topic_id: int,
    request: ShareTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Create or refresh a pending share request for a private topic."""
    result = sharing.share_topic(session, current_user, topic_id, request)
    analytics.track(current_user.id, "topic_shared")
    return result


@router.delete("/{topic_id}/share/{user_id}", response_model=TopicResponse)
async def unshare_topic(
    topic_id: int,
    user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Revoke accepted sharing for a user."""
    return sharing.unshare_topic(session, current_user, topic_id, user_id)


@router.post("/{topic_id}/share/{user_id}/cancel", response_model=TopicResponse)
async def cancel_share_topic_request(
    topic_id: int,
    user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Cancel a pending share request (sender only)."""
    return sharing.cancel_share_request(session, current_user, topic_id, user_id)


@router.post("/{topic_id}/share/accept", response_model=TopicShareDecisionResponse)
async def accept_topic_share(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Accept an incoming topic share request."""
    return sharing.accept_topic_share(session, current_user, topic_id)


@router.post("/{topic_id}/share/decline", response_model=TopicResponse)
async def decline_topic_share(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Decline an incoming topic share request."""
    return sharing.decline_topic_share(session, current_user, topic_id)


@router.post("/{topic_id}/leave-shared", response_model=TopicResponse)
async def leave_shared_topic(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Recipient stops having a private topic shared with them."""
    return sharing.leave_shared_topic(session, current_user, topic_id)
