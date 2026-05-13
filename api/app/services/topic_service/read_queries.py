"""Read-query helpers for topic listing endpoints."""

# pylint: disable=no-member,not-callable

from typing import Optional

from sqlalchemy import and_, case, func, or_
from sqlmodel import Session, select

from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import Topic, User
from app.models.user_topic import UserTopic
from app.schemas.topic import TopicsResponse
from app.services.topic_service.shared import (
    build_topic_response,
    owner_membership_effective_clause,
    precompute_topic_list_data,
)


def build_topics_query(
    *,
    session: Session,
    user_id: Optional[int],
    only_own: bool,
    only_public: bool,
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

    if only_public:
        return (
            select(Topic)
            .where(Topic.visibility == TopicVisibility.PUBLIC)
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .outerjoin(ctq, Topic.id == ctq.c.topic_id)
            .order_by(
                func.coalesce(subq.c.sub_cnt, 0).desc(),
                func.coalesce(ctq.c.concept_cnt, 0).desc(),
            )
        )

    if only_own:
        if user_id is None:
            return None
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
        )

    if user_id is None:
        return (
            select(Topic)
            .where(Topic.visibility == TopicVisibility.PUBLIC)
            .outerjoin(subq, Topic.id == subq.c.topic_id)
            .outerjoin(ctq, Topic.id == ctq.c.topic_id)
            .order_by(
                func.coalesce(subq.c.sub_cnt, 0).desc(),
                func.coalesce(ctq.c.concept_cnt, 0).desc(),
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
        .where(or_(*conditions))
        .outerjoin(subq, Topic.id == subq.c.topic_id)
        .outerjoin(ctq, Topic.id == ctq.c.topic_id)
        .order_by(
            func.coalesce(subq.c.sub_cnt, 0).desc(),
            func.coalesce(ctq.c.concept_cnt, 0).desc(),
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
