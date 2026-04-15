"""
Topics endpoint.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from dataclasses import dataclass
from fastapi import APIRouter, Depends, Query, status, HTTPException
from sqlmodel import Session, select
from sqlalchemy import and_, case, func, or_
from typing import Optional
from app.core.database import get_session
from app.core.security import get_current_user, get_current_user_optional
from app.models.models import Topic, User, Lemma
from app.models.user_lemma_script import UserLemmaScript
from app.models.language_script import LanguageScript
from app.models.concept_topic import ConceptTopic
from app.models.user_topic import UserTopic
from app.models.enums import TopicShareStatus
from app.models.user_notification import UserNotification
from app.models.user_notification import UserNotificationType
from app.schemas.auth import UserResponse as AuthUserResponse
from app.services.subscription_service import is_user_subscriber, get_subscriber_user_ids
from app.schemas.topic import (
    TopicResponse,
    TopicQuotaResponse,
    CreateTopicRequest,
    UpdateTopicRequest,
    TopicsResponse,
    ShareTopicRequest,
    SharedWithResponse,
    SharedWithUserResponse,
    TopicShareDecisionResponse,
)
from app.services.push_service import send_topic_sharing_notification
from app.services.lemma_script_service import build_default_script_text_subquery
from app.services.topic_quota_service import (
    get_owned_topic_count,
    get_topic_islands_limit,
)

router = APIRouter(prefix="/topics", tags=["topics"])


def _user_owns_topic(session: Session, topic_id: int, user_id: int) -> bool:
    """True iff user is first owner or accepted co-owner for topic."""
    if _user_is_first_owner(session, topic_id, user_id):
        return True
    return session.exec(
        select(1).where(
            UserTopic.topic_id == topic_id,
            UserTopic.user_id == user_id,
            UserTopic.owner == True,  # noqa: E712
            UserTopic.shared == True,  # noqa: E712
            UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
        )
    ).first() is not None


def _user_has_accepted_shared_access(session: Session, topic_id: int, user_id: int) -> bool:
    """True iff user has an accepted share for the topic."""
    return session.exec(
        select(1).where(
            UserTopic.topic_id == topic_id,
            UserTopic.user_id == user_id,
            UserTopic.shared == True,  # noqa: E712
            UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
        )
    ).first() is not None


def _user_can_view_topic(
    session: Session,
    topic: Topic,
    current_user: Optional[User],
) -> bool:
    """True iff the topic is public or accessible to the current user."""
    from app.models.enums import TopicVisibility

    if topic.visibility == TopicVisibility.PUBLIC:
        return True
    if current_user is None:
        return False
    return (
        _user_is_first_owner(session, topic.id, current_user.id)
        or _user_has_accepted_shared_access(session, topic.id, current_user.id)
    )


def _owner_membership_effective_clause():
    """Owner membership counts only for direct owners or accepted shares."""
    return (
        (UserTopic.share_requested_by_user_id.is_(None)) |
        (UserTopic.share_status == TopicShareStatus.ACCEPTED.value)
    )


def _user_is_first_owner(session: Session, topic_id: int, user_id: int) -> bool:
    """True iff user_id is the first owner (min user_id among UserTopic.owner=True for topic)."""
    first = _get_first_owner_id_for_topic(session, topic_id)
    return first is not None and first == user_id


def _is_accepted_share(user_topic: UserTopic) -> bool:
    return bool(
        user_topic.shared
        and user_topic.share_status == TopicShareStatus.ACCEPTED.value
    )


@dataclass
class TopicListPrecomputed:
    """Precomputed data for building topic list responses without N+1 queries."""
    counts_map: dict  # topic_id -> (liked_count, subscribed_count)
    shared_with_count_map: dict  # topic_id -> count of accepted or pending share recipients
    user_state_map: dict  # topic_id -> (user_liked, user_subscribed, user_shared, user_topic_owner, user_share_status)
    topic_to_creator_id: dict  # topic_id -> first owner user_id (min user_id among owners)
    creators_map: dict  # user_id -> AuthUserResponse
    is_first_owner_map: dict  # topic_id -> whether current user is that first owner (for leave-shared UI)


def _precompute_topic_list_data(
    session: Session,
    topic_ids: list[int],
    current_user: Optional[User],
) -> TopicListPrecomputed:
    """Bulk-load counts, current user state, first-owner per topic, and creator user data."""
    if not topic_ids:
        return TopicListPrecomputed(
            counts_map={},
            shared_with_count_map={},
            user_state_map={},
            topic_to_creator_id={},
            creators_map={},
            is_first_owner_map={},
        )

    # Counts: one query per metric, grouped by topic_id
    liked_counts = (
        session.exec(
            select(UserTopic.topic_id, func.count().label("cnt"))
            .where(
                UserTopic.topic_id.in_(topic_ids),
                UserTopic.liked == True,  # noqa: E712
            )
            .group_by(UserTopic.topic_id)
        )
    ).all()
    sub_counts = (
        session.exec(
            select(UserTopic.topic_id, func.count().label("cnt"))
            .where(
                UserTopic.topic_id.in_(topic_ids),
                UserTopic.subscribed == True,  # noqa: E712
            )
            .group_by(UserTopic.topic_id)
        )
    ).all()
    counts_by_id = {tid: (0, 0) for tid in topic_ids}
    for row in liked_counts:
        tid, cnt = row[0], row[1]
        prev = counts_by_id.get(tid, (0, 0))
        counts_by_id[tid] = (cnt, prev[1])
    for row in sub_counts:
        tid, cnt = row[0], row[1]
        prev = counts_by_id.get(tid, (0, 0))
        counts_by_id[tid] = (prev[0], cnt)

    _share_recipient_countable = or_(
        and_(
            UserTopic.shared == True,  # noqa: E712
            UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
        ),
        UserTopic.share_status == TopicShareStatus.PENDING.value,
    )
    shared_with_rows = (
        session.exec(
            select(UserTopic.topic_id, func.count().label("cnt"))
            .where(
                UserTopic.topic_id.in_(topic_ids),
                _share_recipient_countable,
            )
            .group_by(UserTopic.topic_id)
        )
    ).all()
    shared_with_count_map = {tid: 0 for tid in topic_ids}
    for row in shared_with_rows:
        tid, cnt = row[0], row[1]
        shared_with_count_map[tid] = int(cnt or 0)

    # Current user's UserTopic rows for these topics
    user_state_map = {}
    if current_user:
        user_topic_rows = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == current_user.id,
                UserTopic.topic_id.in_(topic_ids),
            )
        ).all()
        for ut in user_topic_rows:
            user_state_map[ut.topic_id] = (
                ut.liked,
                ut.subscribed,
                _is_accepted_share(ut),
                ut.owner,
                ut.share_status,
            )
        for tid in topic_ids:
            if tid not in user_state_map:
                user_state_map[tid] = (False, False, False, False, TopicShareStatus.NONE.value)

    # First owner per topic (min user_id among UserTopic.owner=True)
    owner_rows = session.exec(
        select(UserTopic.topic_id, func.min(UserTopic.user_id).label("first_owner_id"))
        .where(
            UserTopic.topic_id.in_(topic_ids),
            UserTopic.owner == True,  # noqa: E712
            _owner_membership_effective_clause(),
        )
        .group_by(UserTopic.topic_id)
    ).all()
    topic_to_creator_id = {tid: uid for tid, uid in owner_rows}
    is_first_owner_map: dict = {}
    if current_user:
        owner_topic_ids_for_user = set(
            session.exec(
                select(UserTopic.topic_id).where(
                    UserTopic.user_id == current_user.id,
                    UserTopic.topic_id.in_(topic_ids),
                    UserTopic.owner == True,  # noqa: E712
                    _owner_membership_effective_clause(),
                )
            ).all()
        )
        for tid in topic_ids:
            fo = topic_to_creator_id.get(tid)
            is_first_owner_map[tid] = (
                fo is not None
                and fo == current_user.id
                and tid in owner_topic_ids_for_user
            )
    creator_ids = list(dict.fromkeys(topic_to_creator_id.values()))
    creators_map = {}
    if creator_ids:
        users = session.exec(select(User).where(User.id.in_(creator_ids))).all()
        subscriber_ids = get_subscriber_user_ids(session, creator_ids)
        for u in users:
            creators_map[u.id] = AuthUserResponse(
                id=u.id,
                username=u.username,
                email=u.email,
                lang_native=u.lang_native,
                lang_learning=u.lang_learning,
                created_at=u.created_at.isoformat(),
                full_name=u.full_name,
                image_url=u.image_url,
                leitner_interval_start=u.leitner_interval_start,
                daily_goal=u.daily_goal,
                is_subscriber=u.id in subscriber_ids,
                is_admin=u.is_admin,
                timezone=u.timezone,
            )

    return TopicListPrecomputed(
        counts_map=counts_by_id,
        shared_with_count_map=shared_with_count_map,
        user_state_map=user_state_map,
        topic_to_creator_id=topic_to_creator_id,
        creators_map=creators_map,
        is_first_owner_map=is_first_owner_map,
    )


def _get_first_owner_id_for_topic(session: Session, topic_id: int) -> Optional[int]:
    """Return the first owner user_id for a topic (min user_id among owners), or None."""
    row = session.exec(
        select(func.min(UserTopic.user_id)).where(
            UserTopic.topic_id == topic_id,
            UserTopic.owner == True,  # noqa: E712
            _owner_membership_effective_clause(),
        )
    ).first()
    return row


def build_topic_response(
    topic: Topic,
    session: Session,
    current_user: Optional[User] = None,
    precomputed: Optional[TopicListPrecomputed] = None,
) -> TopicResponse:
    """Build TopicResponse with computed liked_count, subscribed_count and user status."""
    if precomputed is not None:
        counts = precomputed.counts_map.get(topic.id, (0, 0))
        liked_count, subscribed_count = counts
        shared_with_users_count = precomputed.shared_with_count_map.get(topic.id, 0)
        user_state = precomputed.user_state_map.get(topic.id)
        user_liked = user_state[0] if user_state else None
        user_subscribed = user_state[1] if user_state else None
        user_shared = user_state[2] if user_state else None
        user_topic_owner = user_state[3] if user_state else None
        user_share_status = user_state[4] if user_state else None
        user_is_first_topic_owner = precomputed.is_first_owner_map.get(topic.id)
        created_by_user_id = precomputed.topic_to_creator_id.get(topic.id)
        creator_resp = precomputed.creators_map.get(created_by_user_id) if created_by_user_id else None
        created_by_username = creator_resp.username if creator_resp else None
        created_by_image_url = creator_resp.image_url if creator_resp else None
        created_by_user = creator_resp
    else:
        _swc = session.exec(
            select(func.count()).where(
                UserTopic.topic_id == topic.id,
                or_(
                    and_(
                        UserTopic.shared == True,  # noqa: E712
                        UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                    ),
                    UserTopic.share_status == TopicShareStatus.PENDING.value,
                ),
            )
        ).first()
        shared_with_users_count = int(_swc) if _swc is not None else 0
        # Per-topic queries (single-topic endpoints)
        liked_user_topics = session.exec(
            select(UserTopic).where(
                UserTopic.topic_id == topic.id,
                UserTopic.liked == True  # type: ignore
            )
        ).all()
        liked_count = len(liked_user_topics)

        subscribed_user_topics = session.exec(
            select(UserTopic).where(
                UserTopic.topic_id == topic.id,
                UserTopic.subscribed == True  # type: ignore
            )
        ).all()
        subscribed_count = len(subscribed_user_topics)

        user_liked = None
        user_subscribed = None
        user_shared = None
        user_topic_owner = None
        user_share_status = None
        user_is_first_topic_owner = None

        if current_user:
            user_topic = session.exec(
                select(UserTopic).where(
                    UserTopic.user_id == current_user.id,
                    UserTopic.topic_id == topic.id
                )
            ).first()

            if user_topic:
                user_liked = user_topic.liked
                user_subscribed = user_topic.subscribed
                user_shared = _is_accepted_share(user_topic)
                user_topic_owner = user_topic.owner
                user_share_status = user_topic.share_status
                user_is_first_topic_owner = _user_is_first_owner(
                    session, topic.id, current_user.id
                )
            else:
                user_liked = False
                user_subscribed = False
                user_shared = False
                user_topic_owner = False
                user_share_status = TopicShareStatus.NONE.value
                user_is_first_topic_owner = False

        created_by_user_id = _get_first_owner_id_for_topic(session, topic.id)
        creator = session.get(User, created_by_user_id) if created_by_user_id else None
        created_by_username = creator.username if creator else None
        created_by_image_url = getattr(creator, "image_url", None) if creator else None
        created_by_user = None
        if creator:
            created_by_user = AuthUserResponse(
                id=creator.id,
                username=creator.username,
                email=creator.email,
                lang_native=creator.lang_native,
                lang_learning=creator.lang_learning,
                created_at=creator.created_at.isoformat(),
                full_name=creator.full_name,
                image_url=creator.image_url,
                leitner_interval_start=creator.leitner_interval_start,
                daily_goal=creator.daily_goal,
                is_subscriber=is_user_subscriber(session, creator.id),
                is_admin=creator.is_admin,
                timezone=creator.timezone,
            )

    return TopicResponse(
        id=topic.id,
        name=topic.name,
        description=topic.description,
        icon=topic.icon,
        created_by_user_id=created_by_user_id if created_by_user_id is not None else 0,
        created_by_username=created_by_username,
        created_by_image_url=created_by_image_url,
        created_by_user=created_by_user,
        visibility=topic.visibility,
        liked_count=liked_count,
        subscribed_count=subscribed_count,
        shared_with_users_count=shared_with_users_count,
        user_liked=user_liked,
        user_subscribed=user_subscribed,
        user_shared=user_shared,
        user_topic_owner=user_topic_owner,
        user_share_status=user_share_status,
        user_is_first_topic_owner=user_is_first_topic_owner,
        created_at=topic.created_at
    )


@router.get("", response_model=TopicsResponse)
async def get_topics(
    only_own: bool = False,
    only_public: bool = False,
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items to return; when set, response includes total"),
    offset: int = Query(0, ge=0, description="Number of items to skip (used with limit)"),
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session)
):
    """Get topics, optionally filtered by user.
    
    Args:
        only_own: If True, only return topics created by the current user (requires authentication)
        only_public: If True, return only public topics (any user), ordered by followers then cards desc.
        limit: Optional max items; when set, response includes total count for pagination
        offset: Skip this many items (use with limit)
        current_user: The authenticated user (optional)
    
    When only_public=True: returns only public topics, ordered by # followers desc, then # cards desc.
    When only_own=True and user is authenticated: returns only topics created by that user.
    When only_own=False and only_public=False: see below (own + public + borrowed when logged in)."""
    from app.models.enums import TopicVisibility

    user_id = current_user.id if current_user else None

    # Subqueries for ordering: subscriber count and concept (card) count per topic
    subq = (
        select(UserTopic.topic_id, func.count().label("sub_cnt"))
        .where(UserTopic.subscribed == True)  # noqa: E712
        .group_by(UserTopic.topic_id)
    ).subquery()
    ctq = (
        select(ConceptTopic.topic_id, func.count().label("concept_cnt"))
        .group_by(ConceptTopic.topic_id)
    ).subquery()
    # "Shared" = private topic shared with at least one other user (user_id != owner; in only_own branch user_id is owner)
    _owner_id_for_shared = user_id if user_id is not None else -999
    shared_with_other = (
        select(1)
        .where(
            UserTopic.topic_id == Topic.id,
            UserTopic.user_id != _owner_id_for_shared,
            or_(
                and_(
                    UserTopic.shared == True,  # noqa: E712
                    UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                ),
                UserTopic.share_status == TopicShareStatus.PENDING.value,
            ),
        )
        .exists()
    )
    # Topics where current user is the first owner (creator): min owner user_id per topic.
    # This is stricter than owner=True and protects against legacy bad owner rows.
    first_owner_topic_ids_subq = (
        select(UserTopic.topic_id)
        .where(
            UserTopic.owner == True,  # noqa: E712
            _owner_membership_effective_clause(),
        )
        .group_by(UserTopic.topic_id)
        .having(func.min(UserTopic.user_id) == user_id)
    )

    # Public-only list: all public topics, ordered by followers desc then cards desc
    if only_public:
        query = (
            select(Topic)
            .where(Topic.visibility == TopicVisibility.PUBLIC)
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .outerjoin(ctq, Topic.id == ctq.c.topic_id)
        )
        query = query.order_by(
            func.coalesce(subq.c.sub_cnt, 0).desc(),
            func.coalesce(ctq.c.concept_cnt, 0).desc(),
        )
        if limit is not None:
            count_query = select(func.count()).select_from(query.subquery())
            total = session.exec(count_query).one()
            query = query.offset(offset).limit(limit)
            topics = session.exec(query).all()
            topic_ids = [t.id for t in topics]
            precomputed = _precompute_topic_list_data(session, topic_ids, current_user)
            return TopicsResponse(
                topics=[build_topic_response(t, session, current_user, precomputed) for t in topics],
                total=total,
            )
        topics = session.exec(query).all()
        topic_ids = [t.id for t in topics]
        precomputed = _precompute_topic_list_data(session, topic_ids, current_user)
        return TopicsResponse(
            topics=[build_topic_response(t, session, current_user, precomputed) for t in topics],
        )

    # If only_own is True, require authentication and return only user's topics
    if only_own:
        if user_id is None:
            # Return empty list if not authenticated
            return TopicsResponse(topics=[], total=0 if limit is not None else None)
        query = (
            select(Topic)
            .where(Topic.id.in_(first_owner_topic_ids_subq))
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .outerjoin(ctq, Topic.id == ctq.c.topic_id)
        )
        # Personal: public (by followers), then shared (by cards), then own created (by cards)
        # Sort key: 0=public, 1=shared (private+shared with other), 2=own created (private+not shared)
        sort_key = case(
            (Topic.visibility == TopicVisibility.PUBLIC, 0),
            (and_(Topic.visibility == TopicVisibility.PRIVATE, shared_with_other), 1),
            else_=2,
        )
        query = query.order_by(
            sort_key.asc(),
            case(
                (Topic.visibility == TopicVisibility.PUBLIC, func.coalesce(subq.c.sub_cnt, 0)),
                else_=0,
            ).desc(),
            case(
                (Topic.visibility == TopicVisibility.PRIVATE, func.coalesce(ctq.c.concept_cnt, 0)),
                else_=0,
            ).desc(),
        )
    elif user_id is None:
        # When logged out, return only public topics
        query = (
            select(Topic)
            .where(Topic.visibility == TopicVisibility.PUBLIC)
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .outerjoin(ctq, Topic.id == ctq.c.topic_id)
        )
        # Public list: followers desc, then cards desc
        query = query.order_by(
            func.coalesce(subq.c.sub_cnt, 0).desc(),
            func.coalesce(ctq.c.concept_cnt, 0).desc(),
        )
    else:
        # Get topic IDs where user has subscribed to public topics or has accepted share
        user_topics = session.exec(
            select(UserTopic)
            .join(Topic, Topic.id == UserTopic.topic_id)
            .where(
                UserTopic.user_id == user_id,
                or_(
                    and_(
                        UserTopic.subscribed == True,  # type: ignore
                        Topic.visibility == TopicVisibility.PUBLIC,
                    ),
                    and_(
                        UserTopic.shared == True,  # type: ignore
                        UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                    ),
                )
            )
        ).all()
        borrowed_topic_ids = [ut.topic_id for ut in user_topics]

        # When logged in, return: own (topics where user is first owner), public, borrowed
        conditions = [
            Topic.id.in_(first_owner_topic_ids_subq),
            Topic.visibility == TopicVisibility.PUBLIC
        ]
        if borrowed_topic_ids:
            conditions.append(Topic.id.in_(borrowed_topic_ids))  # type: ignore[attr-defined]

        query = (
            select(Topic)
            .where(or_(*conditions))
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .outerjoin(ctq, Topic.id == ctq.c.topic_id)
        )
        # Public list: followers desc, then cards desc
        query = query.order_by(
            func.coalesce(subq.c.sub_cnt, 0).desc(),
            func.coalesce(ctq.c.concept_cnt, 0).desc(),
        )

    if limit is not None:
        # Pagination: get total count then slice
        count_query = select(func.count()).select_from(query.subquery())
        total = session.exec(count_query).one()
        query = query.offset(offset).limit(limit)
        topics = session.exec(query).all()
        topic_ids = [t.id for t in topics]
        precomputed = _precompute_topic_list_data(session, topic_ids, current_user)
        return TopicsResponse(
            topics=[build_topic_response(t, session, current_user, precomputed) for t in topics],
            total=total
        )
    topics = session.exec(query).all()
    topic_ids = [t.id for t in topics]
    precomputed = _precompute_topic_list_data(session, topic_ids, current_user)
    return TopicsResponse(
        topics=[build_topic_response(t, session, current_user, precomputed) for t in topics]
    )


@router.get("/shared-with-me", response_model=TopicsResponse)
async def get_shared_with_me_topics(
    limit: Optional[int] = Query(None, ge=1, le=100, description="Max items to return"),
    offset: int = Query(0, ge=0, description="Number of items to skip"),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Get topics that other users have shared with the current user (private topics where UserTopic.shared=True for current user)."""
    ctq = (
        select(ConceptTopic.topic_id, func.count().label("concept_cnt"))
        .group_by(ConceptTopic.topic_id)
    ).subquery()
    # Exclude topics where current user is an owner
    owned_by_me = select(UserTopic.topic_id).where(
        UserTopic.user_id == current_user.id,
        UserTopic.owner == True,  # noqa: E712
        _owner_membership_effective_clause(),
    )
    query = (
        select(Topic)
        .join(UserTopic, and_(Topic.id == UserTopic.topic_id, UserTopic.user_id == current_user.id, UserTopic.shared == True, UserTopic.share_status == TopicShareStatus.ACCEPTED.value))  # type: ignore
        .where(~Topic.id.in_(owned_by_me))
        .outerjoin(ctq, Topic.id == ctq.c.topic_id)
    )
    query = query.order_by(func.coalesce(ctq.c.concept_cnt, 0).desc())
    if limit is not None:
        count_query = select(func.count()).select_from(query.subquery())
        total = session.exec(count_query).one()
        topics = session.exec(query.offset(offset).limit(limit)).all()
        topic_ids = [t.id for t in topics]
        precomputed = _precompute_topic_list_data(session, topic_ids, current_user)
        return TopicsResponse(
            topics=[build_topic_response(t, session, current_user, precomputed) for t in topics],
            total=total,
        )
    topics = session.exec(query).all()
    topic_ids = [t.id for t in topics]
    precomputed = _precompute_topic_list_data(session, topic_ids, current_user)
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
    """Get 'Your topic islands': merged ordered stream of (1) own public by followers desc then cards desc,
    (2) private topics shared with me by cards desc, (3) own private by shared-with-others first then cards desc.
    Requires authentication. Supports limit/offset and returns total."""
    from app.models.enums import TopicVisibility

    user_id = current_user.id

    subq = (
        select(UserTopic.topic_id, func.count().label("sub_cnt"))
        .where(UserTopic.subscribed == True)  # noqa: E712
        .group_by(UserTopic.topic_id)
    ).subquery()
    ctq = (
        select(ConceptTopic.topic_id, func.count().label("concept_cnt"))
        .group_by(ConceptTopic.topic_id)
    ).subquery()
    shared_with_other = (
        select(1)
        .where(
            UserTopic.topic_id == Topic.id,
            UserTopic.user_id != user_id,
            or_(
                and_(
                    UserTopic.shared == True,  # noqa: E712
                    UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                ),
                UserTopic.share_status == TopicShareStatus.PENDING.value,
            ),
        )
        .exists()
    )
    owned_topic_ids_subq = (
        select(UserTopic.topic_id)
        .where(
            UserTopic.owner == True,  # noqa: E712
            _owner_membership_effective_clause(),
        )
        .group_by(UserTopic.topic_id)
        .having(func.min(UserTopic.user_id) == user_id)
    )

    # (1) Own public: topic_id, segment=1, sort1=sub_cnt, sort2=concept_cnt
    q1 = (
        select(
            Topic.id.label("topic_id"),
            func.coalesce(subq.c.sub_cnt, 0).label("sort1"),
            func.coalesce(ctq.c.concept_cnt, 0).label("sort2"),
        )
        .select_from(Topic)
        .where(
            Topic.id.in_(owned_topic_ids_subq),
            Topic.visibility == TopicVisibility.PUBLIC,
        )
        .outerjoin(subq, Topic.id == subq.c.topic_id)
        .outerjoin(ctq, Topic.id == ctq.c.topic_id)
    )
    rows1 = session.exec(q1).all()

    # (2) Shared with me: topic_id, segment=2, sort1=0, sort2=concept_cnt
    q2 = (
        select(
            Topic.id.label("topic_id"),
            func.coalesce(ctq.c.concept_cnt, 0).label("sort2"),
        )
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
    )
    rows2 = session.exec(q2).all()

    # (3) Own private: topic_id, segment=3, sort1=shared_with_other (count), sort2=concept_cnt
    shared_flag = (
        select(
            UserTopic.topic_id,
            func.count().label("cnt"),
        )
        .where(
            UserTopic.user_id != user_id,
            or_(
                and_(
                    UserTopic.shared == True,  # noqa: E712
                    UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                ),
                UserTopic.share_status == TopicShareStatus.PENDING.value,
            ),
        )
        .group_by(UserTopic.topic_id)
    ).subquery()
    q3 = (
        select(
            Topic.id.label("topic_id"),
            func.coalesce(shared_flag.c.cnt, 0).label("sort1"),
            func.coalesce(ctq.c.concept_cnt, 0).label("sort2"),
        )
        .select_from(Topic)
        .where(
            Topic.id.in_(owned_topic_ids_subq),
            Topic.visibility == TopicVisibility.PRIVATE,
        )
        .outerjoin(shared_flag, Topic.id == shared_flag.c.topic_id)
        .outerjoin(ctq, Topic.id == ctq.c.topic_id)
    )
    rows3 = session.exec(q3).all()

    # Merge with segment order: 1, 2, 3. Within segment: sort1 desc, sort2 desc.
    def row_with_seg(rows, seg, sort1_default=0):
        return [(r[0], seg, r[1] if len(r) >= 2 else sort1_default, r[2] if len(r) >= 3 else (r[1] if len(r) == 2 else 0)) for r in rows]

    merged = []
    merged.extend(row_with_seg(rows1, 1, 0))  # sort1=sub_cnt, sort2=concept_cnt
    merged.extend((r[0], 2, 0, r[1]) for r in rows2)  # sort1=0, sort2=concept_cnt
    merged.extend(row_with_seg(rows3, 3, 0))  # sort1=shared count, sort2=concept_cnt

    merged.sort(key=lambda x: (x[1], -x[2], -x[3]))  # segment asc, sort1 desc, sort2 desc
    total = len(merged)
    page_ids = [m[0] for m in merged[offset : offset + limit]]

    if not page_ids:
        return TopicsResponse(topics=[], total=total)

    # Fetch Topic rows preserving order
    topics_ordered = []
    for tid in page_ids:
        t = session.get(Topic, tid)
        if t is not None:
            topics_ordered.append(t)
    topic_ids = [t.id for t in topics_ordered]
    precomputed = _precompute_topic_list_data(session, topic_ids, current_user)
    return TopicsResponse(
        topics=[build_topic_response(t, session, current_user, precomputed) for t in topics_ordered],
        total=total,
    )


@router.get("/shared-by-me", response_model=TopicsResponse)
async def get_shared_topics(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Get topics created by the current user that have been shared with other users."""
    from datetime import datetime

    # Topics where current user is owner and another user has an accepted or pending share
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
            and_(
                Topic.id == UserTopic.topic_id,
                UserTopic.user_id == current_user.id,
                UserTopic.owner == True,  # noqa: E712
            ),
        )
        .where(Topic.id.in_(topics_shared_with_other))
        .distinct()
    ).all()
    
    # Build responses with user status
    topic_responses = [
        build_topic_response(topic, session, current_user) 
        for topic in shared_topics
    ]
    
    # Sort by created_at descending (most recent first)
    topic_responses.sort(
        key=lambda t: t.created_at or datetime.min, 
        reverse=True
    )
    
    return TopicsResponse(topics=topic_responses)


@router.get("/quota", response_model=TopicQuotaResponse)
async def get_topic_quota(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """
    Get topic islands quota. Subscribers get unlimited (limit/remaining null).
    """
    owned = get_owned_topic_count(session, current_user.id)
    limit = get_topic_islands_limit(is_user_subscriber(session, current_user.id))
    if limit is None:
        return TopicQuotaResponse(owned_count=owned, limit=None, remaining=None)
    remaining = max(0, limit - owned)
    return TopicQuotaResponse(owned_count=owned, limit=limit, remaining=remaining)


@router.post("", response_model=TopicResponse, status_code=status.HTTP_201_CREATED)
async def create_topic(
    request: CreateTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Create a new topic or return existing one if it already exists for this user."""
    from app.models.enums import TopicVisibility

    topic_name_stripped = request.name.strip()
    topic_name_lower = topic_name_stripped.lower()

    # Enforce unique (user, icon): no topic where current user is owner and has this icon
    icon_value = request.icon.strip() if request.icon else None
    if icon_value:
        existing_by_icon = session.exec(
            select(Topic)
            .join(UserTopic, and_(
                Topic.id == UserTopic.topic_id,
                UserTopic.user_id == current_user.id,
                UserTopic.owner == True,  # noqa: E712
            ))
            .where(Topic.icon == icon_value)
        ).first()
        if existing_by_icon:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="You already use this icon on another topic. Each topic must have a unique icon—please choose a different one.",
            )

    # Check if topic already exists for this user (case-insensitive, among topics they own)
    owned_topic_ids = select(UserTopic.topic_id).where(
        UserTopic.user_id == current_user.id,
        UserTopic.owner == True,  # noqa: E712
    )
    existing_topic = session.exec(
        select(Topic).where(
            Topic.name.ilike(topic_name_lower),  # type: ignore[attr-defined]
            Topic.id.in_(owned_topic_ids),
        )
    ).first()

    if existing_topic:
        return build_topic_response(existing_topic, session, current_user)

    # Free users: enforce topic islands limit
    if not is_user_subscriber(session, current_user.id):
        owned_count = get_owned_topic_count(session, current_user.id)
        limit = get_topic_islands_limit(False)
        if limit is not None and owned_count >= limit:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Maximum number of topic islands reached ({limit}). Get premium for unlimited.",
            )

    # Non-admins cannot create public topics; force private
    visibility = request.visibility or TopicVisibility.PRIVATE
    if not getattr(current_user, "is_admin", False) and visibility == TopicVisibility.PUBLIC:
        visibility = TopicVisibility.PRIVATE

    # Create new topic (no created_by_user_id; ownership in user_topic)
    topic = Topic(
        name=topic_name_stripped,
        description=request.description,
        icon=icon_value,
        visibility=visibility,
    )
    session.add(topic)
    session.commit()
    session.refresh(topic)

    # Record current user as owner
    session.add(
        UserTopic(
            user_id=current_user.id,
            topic_id=topic.id,
            owner=True,
            liked=False,
            subscribed=False,
            shared=False,
            share_status=TopicShareStatus.NONE.value,
        )
    )
    session.commit()

    return build_topic_response(topic, session, current_user)


@router.get("/{topic_id}", response_model=TopicResponse)
async def get_topic(
    topic_id: int,
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session)
):
    """Get a topic by ID."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")

    if not _user_can_view_topic(session, topic, current_user):
        # Do not leak whether a private topic exists.
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")

    return build_topic_response(topic, session, current_user)


@router.put("/{topic_id}", response_model=TopicResponse)
async def update_topic(
    topic_id: int,
    request: UpdateTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Update a topic by ID."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    
    # First owner or co-owner (any UserTopic.owner) may update topic metadata
    if not _user_owns_topic(session, topic_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cannot update another user's topic"
        )

    # Update fields if provided (preserve user's exact casing for name)
    name_stripped = request.name.strip() if request.name is not None else None
    if name_stripped is not None:
        topic.name = name_stripped
    if request.description is not None:
        topic.description = request.description if request.description.strip() else None
    if request.icon is not None:
        new_icon = request.icon.strip() if request.icon.strip() else None
        if new_icon:
            # Enforce unique (user, icon): no other topic where user is owner may use this icon
            other_with_icon = session.exec(
                select(Topic)
                .join(UserTopic, and_(
                    Topic.id == UserTopic.topic_id,
                    UserTopic.user_id == current_user.id,
                    UserTopic.owner == True,  # noqa: E712
                ))
                .where(Topic.icon == new_icon, Topic.id != topic_id)
            ).first()
            if other_with_icon:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="You already use this icon on another topic. Each topic must have a unique icon—please choose a different one.",
                )
        topic.icon = new_icon
    if request.visibility is not None:
        from app.models.enums import TopicVisibility
        new_visibility = request.visibility
        if new_visibility == TopicVisibility.PUBLIC and not getattr(current_user, "is_admin", False):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Only admins can make topics public",
            )
        topic.visibility = new_visibility
        # When switching to public: clear all shared (set shared=False).
        # When switching to private: clear all followers (set subscribed=False).
        user_topics = session.exec(
            select(UserTopic).where(UserTopic.topic_id == topic.id)
        ).all()
        for ut in user_topics:
            if new_visibility == TopicVisibility.PUBLIC and ut.shared:
                ut.shared = False
                ut.owner = False
                ut.share_status = TopicShareStatus.CANCELLED.value
            if new_visibility == TopicVisibility.PRIVATE and ut.subscribed:
                ut.subscribed = False
    
    session.add(topic)
    session.commit()
    session.refresh(topic)
    # Ensure response uses the exact name we accepted (in case of DB/trigger normalization)
    if name_stripped is not None:
        topic.name = name_stripped
    
    return build_topic_response(topic, session, current_user)


@router.post("/{topic_id}/like", response_model=TopicResponse)
async def toggle_like_topic(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Toggle like status for a topic."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found"
        )
    
    # Get or create UserTopic record
    user_topic = session.exec(
        select(UserTopic).where(
            UserTopic.user_id == current_user.id,
            UserTopic.topic_id == topic_id
        )
    ).first()
    
    if user_topic:
        # Toggle liked status
        user_topic.liked = not user_topic.liked
        session.add(user_topic)
    else:
        # Create new UserTopic with liked=True
        user_topic = UserTopic(
            user_id=current_user.id,
            topic_id=topic_id,
            liked=True,
            subscribed=False,
            shared=False,
            share_status=TopicShareStatus.NONE.value,
        )
        session.add(user_topic)
    
    session.commit()
    session.refresh(topic)
    
    return build_topic_response(topic, session, current_user)


@router.post("/{topic_id}/subscribe", response_model=TopicResponse)
async def toggle_subscribe_topic(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Toggle subscribe status for a topic."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found"
        )
    
    # Prevent users from following their own topics
    if _user_owns_topic(session, topic_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="You cannot follow your own topics"
        )
    
    # Prevent users from following private topics
    if topic.visibility == 'private':
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="You cannot follow private topics"
        )
    
    # Get or create UserTopic record
    user_topic = session.exec(
        select(UserTopic).where(
            UserTopic.user_id == current_user.id,
            UserTopic.topic_id == topic_id
        )
    ).first()
    
    newly_subscribed = False
    if user_topic:
        # Toggle subscribed status
        user_topic.subscribed = not user_topic.subscribed
        newly_subscribed = user_topic.subscribed
        session.add(user_topic)
    else:
        # Create new UserTopic with subscribed=True
        user_topic = UserTopic(
            user_id=current_user.id,
            topic_id=topic_id,
            liked=False,
            subscribed=True,
            shared=False,
            share_status=TopicShareStatus.NONE.value,
        )
        session.add(user_topic)
        newly_subscribed = True

    # In-app notifications for topic_followed removed; use push only if added later
    session.commit()
    session.refresh(topic)
    
    return build_topic_response(topic, session, current_user)


@router.post("/{topic_id}/share", response_model=TopicResponse)
async def share_topic(
    topic_id: int,
    request: ShareTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Create or refresh a pending share request for a private topic."""
    from app.models.enums import TopicVisibility

    if not getattr(current_user, "is_admin", False):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only admins can share topics",
        )

    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found"
        )
    
    # Only the first owner may share
    if not _user_is_first_owner(session, topic_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the topic owner can share a topic"
        )

    # Verify topic is private
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only private topics can be shared"
        )
    
    # Verify target user exists
    target_user = session.get(User, request.target_user_id)
    if not target_user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Target user not found"
        )
    
    # Prevent sharing with yourself
    if request.target_user_id == current_user.id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cannot share topic with yourself"
        )

    # Note: Friendship/blocking constraints are enforced in the client flow.
    # Keep the API permissive here so owner-driven share requests remain
    # backwards compatible (including tests and existing integrations).
    
    # Get or create UserTopic record for target user (as pending request)
    user_topic = session.exec(
        select(UserTopic).where(
            UserTopic.user_id == request.target_user_id,
            UserTopic.topic_id == topic_id
        )
    ).first()
    
    from datetime import datetime
    now = datetime.utcnow()
    if not user_topic:
        user_topic = UserTopic(
            user_id=request.target_user_id,
            topic_id=topic_id,
            liked=False,
            subscribed=False,
            shared=False,
            owner=request.is_co_owner,  # desired role on acceptance
            share_status=TopicShareStatus.PENDING.value,
            share_requested_by_user_id=current_user.id,
            share_requested_at=now,
            share_responded_at=None,
        )
        session.add(user_topic)
    else:
        # If an accepted share already exists, changing viewer/co-owner should
        # apply immediately (no new pending request).
        if _is_accepted_share(user_topic):
            role_changed = bool(user_topic.owner) != bool(request.is_co_owner)
            user_topic.owner = request.is_co_owner
            user_topic.shared = True
            user_topic.share_status = TopicShareStatus.ACCEPTED.value
            session.add(user_topic)
            session.commit()
            if role_changed:
                promoted_to_co_owner = bool(request.is_co_owner)
                send_topic_sharing_notification(
                    session,
                    recipient_user_id=request.target_user_id,
                    notification_type=(
                        UserNotificationType.TOPIC_SHARE_REQUEST_ROLE_CO_OWNER
                        if promoted_to_co_owner
                        else UserNotificationType.TOPIC_SHARE_REQUEST_ROLE_VIEWER
                    ),
                    topic_id=topic_id,
                    actor_user_id=current_user.id,
                    title=(
                        f"{current_user.username} made you a co-owner of a topic island"
                        if promoted_to_co_owner
                        else f"{current_user.username} made you a viewer of a topic island"
                    ),
                    body=topic.name,
                    data_type=(
                        UserNotificationType.TOPIC_SHARE_REQUEST_ROLE_CO_OWNER
                        if promoted_to_co_owner
                        else UserNotificationType.TOPIC_SHARE_REQUEST_ROLE_VIEWER
                    ),
                    actor_username=current_user.username,
                )
            session.refresh(topic)
            return build_topic_response(topic, session, current_user)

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


@router.get("/{topic_id}/shared-with", response_model=SharedWithResponse)
async def get_topic_shared_with(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """List users this topic is shared with. Only the topic owner may call."""
    from app.models.enums import TopicVisibility

    if not getattr(current_user, "is_admin", False):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only admins can manage topic sharing",
        )

    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found",
        )
    if not _user_is_first_owner(session, topic_id, current_user.id):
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
            UserTopic.share_status.in_(
                [TopicShareStatus.PENDING.value, TopicShareStatus.ACCEPTED.value]
            ),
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
                id=u.id,
                username=u.username,
                full_name=getattr(u, "full_name", None),
                image_url=getattr(u, "image_url", None),
                is_co_owner=bool(owner_by_uid.get(u.id)),
                share_status=next((ut.share_status for ut in shared_user_topics if ut.user_id == u.id), TopicShareStatus.NONE.value),
                requested_by_user_id=next((ut.share_requested_by_user_id for ut in shared_user_topics if ut.user_id == u.id), None),
            )
            for u in users
        ]
    )


@router.delete("/{topic_id}/share/{user_id}", response_model=TopicResponse)
async def unshare_topic(
    topic_id: int,
    user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Revoke accepted sharing for a user. Pending requests should be cancelled via /cancel."""
    from app.models.enums import TopicVisibility

    if not getattr(current_user, "is_admin", False):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only admins can manage topic sharing",
        )

    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found",
        )
    if not _user_is_first_owner(session, topic_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the topic owner can unshare",
        )
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only private topics can be unshared",
        )

    user_topic = session.exec(
        select(UserTopic).where(
            UserTopic.topic_id == topic_id,
            UserTopic.user_id == user_id,
        )
    ).first()
    if not user_topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic is not shared with this user",
        )
    user_topic.shared = False
    user_topic.owner = False
    user_topic.share_status = TopicShareStatus.CANCELLED.value
    session.add(user_topic)
    session.commit()
    # Notify the receiver that their access was revoked.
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


@router.post("/{topic_id}/share/{user_id}/cancel", response_model=TopicResponse)
async def cancel_share_topic_request(
    topic_id: int,
    user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Cancel a pending share request (sender only)."""
    from app.models.enums import TopicVisibility
    from datetime import datetime

    if not getattr(current_user, "is_admin", False):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only admins can manage topic sharing")
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    if not _user_is_first_owner(session, topic_id, current_user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only the topic owner can cancel requests")
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Only private topics can be shared")

    user_topic = session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic_id, UserTopic.user_id == user_id)
    ).first()
    if not user_topic or user_topic.share_status != TopicShareStatus.PENDING.value:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No pending request for this user")
    user_topic.shared = False
    user_topic.owner = False
    user_topic.share_status = TopicShareStatus.CANCELLED.value
    user_topic.share_responded_at = datetime.utcnow()
    session.add(user_topic)
    session.commit()
    # Remove the original "request received" notification from receiver,
    # since the request no longer exists.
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


@router.post("/{topic_id}/share/accept", response_model=TopicShareDecisionResponse)
async def accept_topic_share(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Accept an incoming topic share request."""
    from datetime import datetime

    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    user_topic = session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic_id, UserTopic.user_id == current_user.id)
    ).first()
    if not user_topic or user_topic.share_status != TopicShareStatus.PENDING.value:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No pending share request found")

    requester_id = user_topic.share_requested_by_user_id
    granted_owner = bool(user_topic.owner)
    user_topic.shared = True
    user_topic.share_status = TopicShareStatus.ACCEPTED.value
    user_topic.share_responded_at = datetime.utcnow()
    session.add(user_topic)
    session.commit()

    # Provision script-level progress rows for the receiver (default script only)
    # for all non-empty lemmas inside the shared topic.
    default_text_subquery = build_default_script_text_subquery()
    lemma_rows = session.exec(
        select(Lemma.id, Lemma.language_code)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .join(ConceptTopic, Lemma.concept_id == ConceptTopic.concept_id)
        .where(
            ConceptTopic.topic_id == topic_id,
        )
        .distinct()
    ).all()
    if lemma_rows:
        lemma_ids = [int(row.id) for row in lemma_rows if row.id is not None]
        default_script_rows = session.exec(
            select(LanguageScript.language_code, LanguageScript.script_id).where(
                LanguageScript.language_code.in_(
                    list({str(row.language_code).lower() for row in lemma_rows})
                ),
                LanguageScript.is_default == True,  # noqa: E712
            )
        ).all()
        default_script_by_lang = {
            str(row.language_code).lower(): int(row.script_id)
            for row in default_script_rows
        }
        units = [
            (
                int(row.id),
                default_script_by_lang.get(str(row.language_code).lower()),
            )
            for row in lemma_rows
            if row.id is not None
        ]
        units = [(lemma_id, script_id) for lemma_id, script_id in units if script_id is not None]
        existing = session.exec(
            select(UserLemmaScript.lemma_id, UserLemmaScript.script_id).where(
                UserLemmaScript.user_id == current_user.id,
                UserLemmaScript.lemma_id.in_(lemma_ids),
            )
        ).all()
        existing_pairs = {(int(row.lemma_id), int(row.script_id)) for row in existing}
        for lemma_id, script_id in units:
            if (lemma_id, script_id) not in existing_pairs:
                session.add(
                    UserLemmaScript(
                        user_id=current_user.id,
                        lemma_id=lemma_id,
                        script_id=script_id,
                        leitner_bin=0,
                        next_review_at=None,
                    )
                )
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


@router.post("/{topic_id}/share/decline", response_model=TopicResponse)
async def decline_topic_share(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Decline an incoming topic share request."""
    from datetime import datetime

    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    user_topic = session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic_id, UserTopic.user_id == current_user.id)
    ).first()
    if not user_topic or user_topic.share_status != TopicShareStatus.PENDING.value:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No pending share request found")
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


@router.post("/{topic_id}/leave-shared", response_model=TopicResponse)
async def leave_shared_topic(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Recipient stops having a private topic shared with them (sets UserTopic.shared=False for self)."""
    from app.models.enums import TopicVisibility

    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found",
        )
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only privately shared topics can be left this way",
        )
    if _user_is_first_owner(session, topic_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Topic owners should manage sharing from topic settings",
        )

    user_topic = session.exec(
        select(UserTopic).where(
            UserTopic.topic_id == topic_id,
            UserTopic.user_id == current_user.id,
        )
    ).first()
    if not user_topic or not _is_accepted_share(user_topic):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="This topic is not shared with you",
        )

    requester_id = user_topic.share_requested_by_user_id
    user_topic.shared = False
    user_topic.owner = False
    user_topic.share_status = TopicShareStatus.CANCELLED.value
    session.add(user_topic)
    session.commit()
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)


@router.delete("/{topic_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_topic(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """Delete a topic by ID. Only the topic creator can delete it.
    
    IMPORTANT: This operation preserves all underlying data:
    - Concepts are NOT deleted (they remain in the database)
    - Lemmas are NOT deleted (they remain in the database)
    - UserLemmaScript progress rows are NOT deleted (user progress is preserved)
    
    Only the topic itself and its associations (ConceptTopic, UserTopic) are removed.
    """
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Topic not found"
        )
    
    # Only the first owner may delete the topic
    if not _user_is_first_owner(session, topic_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cannot delete another user's topic"
        )

    # Delete all ConceptTopic records that reference this topic
    # This removes the association between concepts and this topic, but does NOT delete the concepts themselves
    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.topic_id == topic_id)
    ).all()
    for concept_topic in concept_topics:
        session.delete(concept_topic)
    
    # Delete all UserTopic records that reference this topic
    # This removes user subscriptions to this topic, but does NOT delete user data
    user_topics = session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic_id)
    ).all()
    for user_topic in user_topics:
        session.delete(user_topic)
    
    # Delete the topic itself
    # Note: Concepts, Lemmas, and UserLemmaScript progress rows remain intact
    session.delete(topic)
    session.commit()
    
    return None

