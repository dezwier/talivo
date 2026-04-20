"""Topics read endpoints."""

from datetime import datetime
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import and_, case, func, or_
from sqlmodel import Session, select

from app.api.v1.endpoints.topics_shared import (
    build_topic_response,
    owner_membership_effective_clause,
    precompute_topic_list_data,
    user_can_view_topic,
    user_is_first_owner,
)
from app.core.database import get_session
from app.core.security import get_current_user, get_current_user_optional
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import Topic, User
from app.models.user_topic import UserTopic
from app.schemas.topic import SharedWithResponse, SharedWithUserResponse, TopicQuotaResponse, TopicResponse, TopicsResponse
from app.services.subscription_service import is_user_subscriber
from app.services.topic_quota_service import get_owned_topic_count, get_topic_islands_limit

router = APIRouter(prefix="/topics", tags=["topics"])


@router.get("", response_model=TopicsResponse)
async def get_topics(
    only_own: bool = False,
    only_public: bool = False,
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items to return; when set, response includes total"),
    offset: int = Query(0, ge=0, description="Number of items to skip (used with limit)"),
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session),
):
    """Get topics, optionally filtered by user."""
    user_id = current_user.id if current_user else None
    subq = (
        select(UserTopic.topic_id, func.count().label("sub_cnt"))
        .where(UserTopic.subscribed == True)  # noqa: E712
        .group_by(UserTopic.topic_id)
    ).subquery()
    ctq = (
        select(ConceptTopic.topic_id, func.count().label("concept_cnt")).group_by(ConceptTopic.topic_id)
    ).subquery()
    owner_id_for_shared = user_id if user_id is not None else -999
    shared_with_other = (
        select(1)
        .where(
            UserTopic.topic_id == Topic.id,
            UserTopic.user_id != owner_id_for_shared,
            or_(
                and_(UserTopic.shared == True, UserTopic.share_status == TopicShareStatus.ACCEPTED.value),  # noqa: E712
                UserTopic.share_status == TopicShareStatus.PENDING.value,
            ),
        )
        .exists()
    )
    first_owner_topic_ids_subq = (
        select(UserTopic.topic_id)
        .where(UserTopic.owner == True, owner_membership_effective_clause())  # noqa: E712
        .group_by(UserTopic.topic_id)
        .having(func.min(UserTopic.user_id) == user_id)
    )

    if only_public:
        query = (
            select(Topic)
            .where(Topic.visibility == TopicVisibility.PUBLIC)
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .outerjoin(ctq, Topic.id == ctq.c.topic_id)
            .order_by(func.coalesce(subq.c.sub_cnt, 0).desc(), func.coalesce(ctq.c.concept_cnt, 0).desc())
        )
        if limit is not None:
            total = session.exec(select(func.count()).select_from(query.subquery())).one()
            topics = session.exec(query.offset(offset).limit(limit)).all()
            precomputed = precompute_topic_list_data(session, [t.id for t in topics], current_user)
            return TopicsResponse(
                topics=[build_topic_response(t, session, current_user, precomputed) for t in topics],
                total=total,
            )
        topics = session.exec(query).all()
        precomputed = precompute_topic_list_data(session, [t.id for t in topics], current_user)
        return TopicsResponse(topics=[build_topic_response(t, session, current_user, precomputed) for t in topics])

    if only_own:
        if user_id is None:
            return TopicsResponse(topics=[], total=0 if limit is not None else None)
        query = (
            select(Topic)
            .where(Topic.id.in_(first_owner_topic_ids_subq))
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .outerjoin(ctq, Topic.id == ctq.c.topic_id)
        )
        sort_key = case(
            (Topic.visibility == TopicVisibility.PUBLIC, 0),
            (and_(Topic.visibility == TopicVisibility.PRIVATE, shared_with_other), 1),
            else_=2,
        )
        query = query.order_by(
            sort_key.asc(),
            case((Topic.visibility == TopicVisibility.PUBLIC, func.coalesce(subq.c.sub_cnt, 0)), else_=0).desc(),
            case((Topic.visibility == TopicVisibility.PRIVATE, func.coalesce(ctq.c.concept_cnt, 0)), else_=0).desc(),
        )
    elif user_id is None:
        query = (
            select(Topic)
            .where(Topic.visibility == TopicVisibility.PUBLIC)
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .outerjoin(ctq, Topic.id == ctq.c.topic_id)
            .order_by(func.coalesce(subq.c.sub_cnt, 0).desc(), func.coalesce(ctq.c.concept_cnt, 0).desc())
        )
    else:
        user_topics = session.exec(
            select(UserTopic)
            .join(Topic, Topic.id == UserTopic.topic_id)
            .where(
                UserTopic.user_id == user_id,
                or_(
                    and_(UserTopic.subscribed == True, Topic.visibility == TopicVisibility.PUBLIC),  # noqa: E712
                    and_(
                        UserTopic.shared == True,  # noqa: E712
                        UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                    ),
                ),
            )
        ).all()
        borrowed_topic_ids = [ut.topic_id for ut in user_topics]
        conditions = [Topic.id.in_(first_owner_topic_ids_subq), Topic.visibility == TopicVisibility.PUBLIC]
        if borrowed_topic_ids:
            conditions.append(Topic.id.in_(borrowed_topic_ids))
        query = (
            select(Topic)
            .where(or_(*conditions))
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .outerjoin(ctq, Topic.id == ctq.c.topic_id)
            .order_by(func.coalesce(subq.c.sub_cnt, 0).desc(), func.coalesce(ctq.c.concept_cnt, 0).desc())
        )

    if limit is not None:
        total = session.exec(select(func.count()).select_from(query.subquery())).one()
        topics = session.exec(query.offset(offset).limit(limit)).all()
        precomputed = precompute_topic_list_data(session, [t.id for t in topics], current_user)
        return TopicsResponse(
            topics=[build_topic_response(t, session, current_user, precomputed) for t in topics],
            total=total,
        )

    topics = session.exec(query).all()
    precomputed = precompute_topic_list_data(session, [t.id for t in topics], current_user)
    return TopicsResponse(topics=[build_topic_response(t, session, current_user, precomputed) for t in topics])


@router.get("/shared-with-me", response_model=TopicsResponse)
async def get_shared_with_me_topics(
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items to return"),
    offset: int = Query(0, ge=0, description="Number of items to skip"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get topics that other users have shared with the current user."""
    ctq = (
        select(ConceptTopic.topic_id, func.count().label("concept_cnt")).group_by(ConceptTopic.topic_id)
    ).subquery()
    owned_by_me = select(UserTopic.topic_id).where(
        UserTopic.user_id == current_user.id,
        UserTopic.owner == True,  # noqa: E712
        owner_membership_effective_clause(),
    )
    query = (
        select(Topic)
        .join(
            UserTopic,
            and_(
                Topic.id == UserTopic.topic_id,
                UserTopic.user_id == current_user.id,
                UserTopic.shared == True,  # noqa: E712
                UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
            ),
        )
        .where(~Topic.id.in_(owned_by_me))
        .outerjoin(ctq, Topic.id == ctq.c.topic_id)
        .order_by(func.coalesce(ctq.c.concept_cnt, 0).desc())
    )
    if limit is not None:
        total = session.exec(select(func.count()).select_from(query.subquery())).one()
        topics = session.exec(query.offset(offset).limit(limit)).all()
        precomputed = precompute_topic_list_data(session, [t.id for t in topics], current_user)
        return TopicsResponse(
            topics=[build_topic_response(t, session, current_user, precomputed) for t in topics],
            total=total,
        )
    topics = session.exec(query).all()
    precomputed = precompute_topic_list_data(session, [t.id for t in topics], current_user)
    return TopicsResponse(
        topics=[build_topic_response(t, session, current_user, precomputed) for t in topics],
        total=len(topics),
    )


@router.get("/your-islands", response_model=TopicsResponse)
async def get_your_topic_islands(
    limit: int = Query(3, ge=1, le=100, description="Max items to return"),
    offset: int = Query(0, ge=0, description="Number of items to skip"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get merged list of own public, shared-with-me, and own private topic islands."""
    user_id = current_user.id
    subq = (
        select(UserTopic.topic_id, func.count().label("sub_cnt"))
        .where(UserTopic.subscribed == True)  # noqa: E712
        .group_by(UserTopic.topic_id)
    ).subquery()
    ctq = (
        select(ConceptTopic.topic_id, func.count().label("concept_cnt")).group_by(ConceptTopic.topic_id)
    ).subquery()
    owned_topic_ids_subq = (
        select(UserTopic.topic_id)
        .where(UserTopic.owner == True, owner_membership_effective_clause())  # noqa: E712
        .group_by(UserTopic.topic_id)
        .having(func.min(UserTopic.user_id) == user_id)
    )
    rows1 = session.exec(
        select(
            Topic.id.label("topic_id"),
            func.coalesce(subq.c.sub_cnt, 0).label("sort1"),
            func.coalesce(ctq.c.concept_cnt, 0).label("sort2"),
        )
        .select_from(Topic)
        .where(Topic.id.in_(owned_topic_ids_subq), Topic.visibility == TopicVisibility.PUBLIC)
        .outerjoin(subq, Topic.id == subq.c.topic_id)
        .outerjoin(ctq, Topic.id == ctq.c.topic_id)
    ).all()
    rows2 = session.exec(
        select(Topic.id.label("topic_id"), func.coalesce(ctq.c.concept_cnt, 0).label("sort2"))
        .select_from(Topic)
        .join(
            UserTopic,
            and_(
                Topic.id == UserTopic.topic_id,
                UserTopic.user_id == user_id,
                UserTopic.shared == True,  # noqa: E712
                UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
            ),
        )
        .where(~Topic.id.in_(owned_topic_ids_subq))
        .outerjoin(ctq, Topic.id == ctq.c.topic_id)
    ).all()
    shared_flag = (
        select(UserTopic.topic_id, func.count().label("cnt"))
        .where(
            UserTopic.user_id != user_id,
            or_(
                and_(UserTopic.shared == True, UserTopic.share_status == TopicShareStatus.ACCEPTED.value),  # noqa: E712
                UserTopic.share_status == TopicShareStatus.PENDING.value,
            ),
        )
        .group_by(UserTopic.topic_id)
    ).subquery()
    rows3 = session.exec(
        select(
            Topic.id.label("topic_id"),
            func.coalesce(shared_flag.c.cnt, 0).label("sort1"),
            func.coalesce(ctq.c.concept_cnt, 0).label("sort2"),
        )
        .select_from(Topic)
        .where(Topic.id.in_(owned_topic_ids_subq), Topic.visibility == TopicVisibility.PRIVATE)
        .outerjoin(shared_flag, Topic.id == shared_flag.c.topic_id)
        .outerjoin(ctq, Topic.id == ctq.c.topic_id)
    ).all()

    merged = []
    merged.extend([(r[0], 1, r[1], r[2]) for r in rows1])
    merged.extend([(r[0], 2, 0, r[1]) for r in rows2])
    merged.extend([(r[0], 3, r[1], r[2]) for r in rows3])
    merged.sort(key=lambda x: (x[1], -x[2], -x[3]))
    total = len(merged)
    page_ids = [row[0] for row in merged[offset : offset + limit]]
    if not page_ids:
        return TopicsResponse(topics=[], total=total)
    topics_ordered = []
    for topic_id in page_ids:
        topic = session.get(Topic, topic_id)
        if topic is not None:
            topics_ordered.append(topic)
    precomputed = precompute_topic_list_data(session, [t.id for t in topics_ordered], current_user)
    return TopicsResponse(
        topics=[build_topic_response(t, session, current_user, precomputed) for t in topics_ordered],
        total=total,
    )


@router.get("/shared-by-me", response_model=TopicsResponse)
async def get_shared_topics(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get topics created by current user that are shared with other users."""
    topics_shared_with_other = select(UserTopic.topic_id).where(
        UserTopic.user_id != current_user.id,
        or_(
            and_(
                UserTopic.shared == True,  # noqa: E712
                UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
            ),
            UserTopic.share_status == TopicShareStatus.PENDING.value,
        ),
    )
    shared_topics = session.exec(
        select(Topic)
        .join(
            UserTopic,
            and_(Topic.id == UserTopic.topic_id, UserTopic.user_id == current_user.id, UserTopic.owner == True),  # noqa: E712
        )
        .where(Topic.id.in_(topics_shared_with_other))
        .distinct()
    ).all()
    topic_responses = [build_topic_response(topic, session, current_user) for topic in shared_topics]
    topic_responses.sort(key=lambda topic: topic.created_at or datetime.min, reverse=True)
    return TopicsResponse(topics=topic_responses)


@router.get("/quota", response_model=TopicQuotaResponse)
async def get_topic_quota(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get topic islands quota."""
    owned = get_owned_topic_count(session, current_user.id)
    limit = get_topic_islands_limit(is_user_subscriber(session, current_user.id))
    if limit is None:
        return TopicQuotaResponse(owned_count=owned, limit=None, remaining=None)
    return TopicQuotaResponse(owned_count=owned, limit=limit, remaining=max(0, limit - owned))


@router.get("/{topic_id}", response_model=TopicResponse)
async def get_topic(
    topic_id: int,
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session),
):
    """Get a topic by ID."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    if not user_can_view_topic(session, topic, current_user):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    return build_topic_response(topic, session, current_user)


@router.get("/{topic_id}/shared-with", response_model=SharedWithResponse)
async def get_topic_shared_with(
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
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    if not user_is_first_owner(session, topic_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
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
                image_url=getattr(user, "image_url", None),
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
