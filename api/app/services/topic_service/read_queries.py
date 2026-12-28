"""Read-query helpers for topic listing endpoints."""

# pylint: disable=no-member,not-callable

from datetime import datetime
from typing import Optional

from sqlalchemy import and_, case, func, or_
from sqlmodel import Session, select

from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicShareStatus, TopicVisibility, TopicWordType
from app.models.models import Topic, User
from app.models.user_topic import UserTopic
from app.schemas.topic import TopicsResponse
from app.services.topic_service.shared import (
    build_topic_response,
    of_word_type,
    owner_membership_effective_clause,
    precompute_topic_list_data,
)


def vocab_pack_order():
    """Word decks in level and pack order: "A1.1 Vocab", "A1.2 Vocab" ... "A1.10 Vocab", "A2.1 Vocab".
    Within a level a shorter name is a smaller pack number (portable SQL: SQLite and Postgres)."""
    is_pack = Topic.name.like("__.% Vocab")
    return (
        case((is_pack, 0), else_=1).asc(),
        func.substr(Topic.name, 1, 2).asc(),
        func.length(Topic.name).asc(),
        func.lower(Topic.name).asc(),
        Topic.id.asc(),
    )


def _kind_conditions(word_type: Optional[TopicWordType]) -> list:
    """The ``where`` conditions of an optional deck kind filter."""
    return [] if word_type is None else [of_word_type(word_type)]


def build_topics_query(
    *,
    session: Session,
    user_id: Optional[int],
    only_own: bool,
    only_public: bool,
    word_type: Optional[TopicWordType] = None,
):
    """Build the canonical topic list query used by /topics."""
    subq = (
        select(UserTopic.topic_id, func.count().label("sub_cnt"))
        .where(UserTopic.subscribed == True)  # noqa: E712
        .group_by(UserTopic.topic_id)
    ).subquery()
    ctq = (
        select(ConceptTopic.topic_id, func.count().label("concept_cnt"))
        .group_by(ConceptTopic.topic_id)
    ).subquery()
    owner_id_for_shared = user_id if user_id is not None else -999
    shared_with_other = (
        select(1)
        .where(
            UserTopic.topic_id == Topic.id,
            UserTopic.user_id != owner_id_for_shared,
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
    first_owner_topic_ids_subq = (
        select(UserTopic.topic_id)
        .where(
            UserTopic.owner == True,  # noqa: E712
            owner_membership_effective_clause(),
        )
        .group_by(UserTopic.topic_id)
        .having(func.min(UserTopic.user_id) == user_id)
    )

    of_kind = _kind_conditions(word_type)

    if only_public:
        conditions = [Topic.visibility == TopicVisibility.PUBLIC, *of_kind]
        query = select(Topic).where(*conditions).outerjoin(subq, Topic.id == subq.c.topic_id)
        if word_type == TopicWordType.WORDS:
            return query.order_by(*vocab_pack_order())
        return query.order_by(
            func.coalesce(subq.c.sub_cnt, 0).desc(),
            func.lower(Topic.name).asc(),
            Topic.id.asc(),
        )

    if only_own:
        if user_id is None:
            return None
        query = (
            select(Topic)
            .where(Topic.id.in_(first_owner_topic_ids_subq), *of_kind)
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .outerjoin(ctq, Topic.id == ctq.c.topic_id)
        )
        sort_key = case(
            (Topic.visibility == TopicVisibility.PUBLIC, 0),
            (and_(Topic.visibility == TopicVisibility.PRIVATE, shared_with_other), 1),
            else_=2,
        )
        return query.order_by(
            sort_key.asc(),
            case(
                (Topic.visibility == TopicVisibility.PUBLIC, func.coalesce(subq.c.sub_cnt, 0)),
                else_=0,
            ).desc(),
            case(
                (Topic.visibility == TopicVisibility.PRIVATE, func.coalesce(ctq.c.concept_cnt, 0)),
                else_=0,
            ).desc(),
            Topic.id.asc(),  # unique tiebreaker: stable offset/limit pages
        )

    if user_id is None:
        return (
            select(Topic)
            .where(Topic.visibility == TopicVisibility.PUBLIC, *of_kind)
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .order_by(
                func.coalesce(subq.c.sub_cnt, 0).desc(),
                func.lower(Topic.name).asc(),
                Topic.id.asc(),
            )
        )

    user_topics = session.exec(
        select(UserTopic)
        .join(Topic, Topic.id == UserTopic.topic_id)
        .where(
            UserTopic.user_id == user_id,
            or_(
                and_(
                    UserTopic.subscribed == True,  # noqa: E712
                    Topic.visibility == TopicVisibility.PUBLIC,
                ),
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
    return (
        select(Topic)
        .where(or_(*conditions), *of_kind)
        .outerjoin(subq, Topic.id == subq.c.topic_id)
        .outerjoin(ctq, Topic.id == ctq.c.topic_id)
        .order_by(
            func.coalesce(subq.c.sub_cnt, 0).desc(),
            func.coalesce(ctq.c.concept_cnt, 0).desc(),
            Topic.id.asc(),
        )
    )


def execute_topics_query(
    *,
    session: Session,
    query,
    current_user: Optional[User],
    limit: Optional[int],
    offset: int,
) -> TopicsResponse:
    """Execute a topics query and build TopicsResponse with precomputed metadata."""
    if query is None:
        return TopicsResponse(topics=[], total=0 if limit is not None else None)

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
        topics=[build_topic_response(t, session, current_user, precomputed) for t in topics]
    )


def query_shared_with_me(
    *,
    session: Session,
    current_user: User,
    limit: Optional[int],
    offset: int,
    word_type: Optional[TopicWordType] = None,
) -> TopicsResponse:
    """Topics other users have shared with the current user (excluding own)."""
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
        .where(~Topic.id.in_(owned_by_me), *_kind_conditions(word_type))
        .outerjoin(ctq, Topic.id == ctq.c.topic_id)
        .order_by(func.coalesce(ctq.c.concept_cnt, 0).desc(), Topic.id.asc())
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


def query_your_islands(
    *,
    session: Session,
    current_user: User,
    limit: int,
    offset: int,
    word_type: Optional[TopicWordType] = None,
) -> TopicsResponse:
    """Merged list of own public, shared-with-me, and own private topic islands."""
    user_id = current_user.id
    of_kind = _kind_conditions(word_type)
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
        .where(Topic.id.in_(owned_topic_ids_subq), Topic.visibility == TopicVisibility.PUBLIC, *of_kind)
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
        .where(~Topic.id.in_(owned_topic_ids_subq), *of_kind)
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
        .where(Topic.id.in_(owned_topic_ids_subq), Topic.visibility == TopicVisibility.PRIVATE, *of_kind)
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


def query_shared_by_me(
    *,
    session: Session,
    current_user: User,
) -> TopicsResponse:
    """Topics owned by current user that are shared with other users."""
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
