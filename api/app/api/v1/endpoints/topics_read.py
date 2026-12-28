"""Topics read endpoints."""

from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from lfd_account import resolve_avatar
from sqlmodel import Session, select

from app.core.database import get_session
from app.core.security import get_current_user, get_current_user_optional
from app.models.enums import TopicShareStatus, TopicVisibility, TopicWordType
from app.models.models import User
from app.models.user_topic import UserTopic
from app.schemas.topic import (
    SharedWithResponse,
    SharedWithUserResponse,
    TopicQuotaResponse,
    TopicResponse,
    TopicsResponse,
)
from app.services.subscription_service import is_user_subscriber
from app.services.topic_service import (
    build_topics_query,
    execute_topics_query,
    query_shared_by_me,
    query_shared_with_me,
    query_your_islands,
)
from app.services.topic_service.quota import get_owned_topic_count, get_topic_islands_limit
from app.services.topic_service.shared import (
    build_topic_response,
    require_first_topic_owner,
    require_topic,
    user_can_view_topic,
)

router = APIRouter(prefix="/topics", tags=["topics"])


@router.get("", response_model=TopicsResponse)
def get_topics(
    only_own: bool = False,
    only_public: bool = False,
    word_type: Optional[TopicWordType] = Query(None, description="Filter by deck kind (words or sentences)"),
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items to return; when set, response includes total"),
    offset: int = Query(0, ge=0, description="Number of items to skip (used with limit)"),
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session),
):
    """Get topics, optionally filtered by user."""
    user_id = current_user.id if current_user else None
    query = build_topics_query(
        session=session,
        user_id=user_id,
        only_own=only_own,
        only_public=only_public,
        word_type=word_type,
    )
    return execute_topics_query(
        session=session,
        query=query,
        current_user=current_user,
        limit=limit,
        offset=offset,
    )


@router.get("/shared-with-me", response_model=TopicsResponse)
def get_shared_with_me_topics(
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items to return"),
    offset: int = Query(0, ge=0, description="Number of items to skip"),
    word_type: Optional[TopicWordType] = Query(None, description="Filter by deck kind (words or sentences)"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get topics that other users have shared with the current user."""
    return query_shared_with_me(
        session=session, current_user=current_user, limit=limit, offset=offset, word_type=word_type
    )


@router.get("/your-islands", response_model=TopicsResponse)
def get_your_topic_islands(
    limit: int = Query(3, ge=1, le=100, description="Max items to return"),
    offset: int = Query(0, ge=0, description="Number of items to skip"),
    word_type: Optional[TopicWordType] = Query(None, description="Filter by deck kind (words or sentences)"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get merged list of own public, shared-with-me, and own private topic islands."""
    return query_your_islands(
        session=session, current_user=current_user, limit=limit, offset=offset, word_type=word_type
    )


@router.get("/shared-by-me", response_model=TopicsResponse)
def get_shared_topics(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get topics created by current user that are shared with other users."""
    return query_shared_by_me(session=session, current_user=current_user)


@router.get("/quota", response_model=TopicQuotaResponse)
def get_topic_quota(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get topic islands quota."""
    owned = get_owned_topic_count(session, current_user.id)
    is_admin = getattr(current_user, "is_admin", False)
    limit = get_topic_islands_limit(
        is_user_subscriber(session, current_user.id), is_admin=is_admin
    )
    if limit is None:
        return TopicQuotaResponse(owned_count=owned, limit=None, remaining=None)
    return TopicQuotaResponse(owned_count=owned, limit=limit, remaining=max(0, limit - owned))


@router.get("/{topic_id}", response_model=TopicResponse)
def get_topic(
    topic_id: int,
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session),
):
    """Get a topic by ID."""
    topic = require_topic(session, topic_id)
    if not user_can_view_topic(session, topic, current_user):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    return build_topic_response(topic, session, current_user)


@router.get("/{topic_id}/shared-with", response_model=SharedWithResponse)
def get_topic_shared_with(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """List users this topic is shared with. Only the topic owner may call."""
    if not getattr(current_user, "is_admin", False):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only admins can manage topic sharing",
        )
    topic = require_topic(session, topic_id)
    require_first_topic_owner(
        session,
        topic_id,
        current_user.id,
        detail="Only the topic owner can list shared-with users",
    )
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only private topics have a shared-with list",
        )

    shared_user_topics = session.exec(
        select(UserTopic).where(
            UserTopic.topic_id == topic_id,
            UserTopic.share_status.in_([TopicShareStatus.PENDING.value, TopicShareStatus.ACCEPTED.value]),
        )
    ).all()
    user_ids = [ut.user_id for ut in shared_user_topics]
    if not user_ids:
        return SharedWithResponse(users=[])
    users = session.exec(select(User).where(User.id.in_(user_ids))).all()
    owner_by_uid = {ut.user_id: ut.owner for ut in shared_user_topics}
    return SharedWithResponse(
        users=[
            SharedWithUserResponse(
                id=user.id,
                username=user.username,
                full_name=getattr(user, "full_name", None),
                avatar=resolve_avatar(user.avatar, user.id),
                is_co_owner=bool(owner_by_uid.get(user.id)),
                share_status=next(
                    (ut.share_status for ut in shared_user_topics if ut.user_id == user.id),
                    TopicShareStatus.NONE.value,
                ),
                requested_by_user_id=next(
                    (ut.share_requested_by_user_id for ut in shared_user_topics if ut.user_id == user.id),
                    None,
                ),
            )
            for user in users
        ]
    )
