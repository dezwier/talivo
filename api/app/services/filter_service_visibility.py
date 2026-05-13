"""Visibility filters reused by dictionary/query services."""
from typing import Optional

from sqlalchemy import and_
from sqlmodel import or_, select

from app.models.models import Concept, ConceptTopic, Topic, UserTopic
from app.models.enums import TopicShareStatus, TopicVisibility


def apply_user_id_filter(query, user_id: Optional[int], only_own_concepts: bool = False):
    """Apply user_id filter to concept query."""
    if user_id is None:
        return query.where(False)  # Logged out: no concepts

    if only_own_concepts:
        return query.where(Concept.user_id == user_id)

    topic_owners = (
        select(UserTopic.user_id)
        .where(
            UserTopic.topic_id == Topic.id,
            UserTopic.owner == True,  # noqa: E712
        )
        .correlate(Topic)
    )
    subscribed_topics_subquery = (
        select(ConceptTopic.concept_id)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .join(UserTopic, and_(
            UserTopic.topic_id == Topic.id,
            UserTopic.user_id == user_id,
            UserTopic.subscribed == True  # type: ignore
        ))
        .join(Concept, Concept.id == ConceptTopic.concept_id)
        .where(
            and_(
                Topic.visibility == TopicVisibility.PUBLIC,
                Concept.user_id.in_(topic_owners)
            )
        )
        .distinct()
        .subquery()
    )

    editable_topics_subquery = (
        select(ConceptTopic.concept_id)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .join(UserTopic, and_(
            UserTopic.topic_id == Topic.id,
            UserTopic.user_id == user_id,
            or_(
                and_(
                    UserTopic.owner == True,  # noqa: E712
                    or_(
                        UserTopic.share_requested_by_user_id.is_(None),
                        UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                    ),
                ),
                and_(
                    UserTopic.shared == True,  # type: ignore
                    UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                ),
            ),
        ))
        .distinct()
        .subquery()
    )

    return query.where(
        or_(
            Concept.user_id == user_id,
            Concept.id.in_(select(subscribed_topics_subquery.c.concept_id)),
            Concept.id.in_(select(editable_topics_subquery.c.concept_id)),
        )
    )


def concept_dictionary_visible_for_user(user_id_column):
    """SQL boolean expression for concept visibility to a given user."""
    topic_owners = (
        select(UserTopic.user_id)
        .where(
            UserTopic.topic_id == Topic.id,
            UserTopic.owner == True,  # noqa: E712
        )
        .correlate(Topic)
    )
    subscribed_topics_subquery = (
        select(ConceptTopic.concept_id)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .join(
            UserTopic,
            and_(
                UserTopic.topic_id == Topic.id,
                UserTopic.user_id == user_id_column,
                UserTopic.subscribed == True,  # type: ignore
            ),
        )
        .join(Concept, Concept.id == ConceptTopic.concept_id)
        .where(
            and_(
                Topic.visibility == TopicVisibility.PUBLIC,
                Concept.user_id.in_(topic_owners),
            )
        )
        .distinct()
        .subquery()
    )
    editable_topics_subquery = (
        select(ConceptTopic.concept_id)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .join(
            UserTopic,
            and_(
                UserTopic.topic_id == Topic.id,
                UserTopic.user_id == user_id_column,
                or_(
                    and_(
                        UserTopic.owner == True,  # noqa: E712
                        or_(
                            UserTopic.share_requested_by_user_id.is_(None),
                            UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                        ),
                    ),
                    and_(
                        UserTopic.shared == True,  # type: ignore
                        UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                    ),
                ),
            ),
        )
        .distinct()
        .subquery()
    )
    return or_(
        Concept.user_id == user_id_column,
        Concept.id.in_(select(subscribed_topics_subquery.c.concept_id)),
        Concept.id.in_(select(editable_topics_subquery.c.concept_id)),
    )
