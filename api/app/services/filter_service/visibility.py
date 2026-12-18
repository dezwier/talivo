"""Visibility filters reused by dictionary/query services."""
from typing import Optional

from sqlalchemy import and_
from sqlmodel import or_, select

from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import Concept, ConceptTopic, Topic, UserTopic


def apply_user_id_filter(query, user_id: Optional[int], only_own_concepts: bool = False):
    """The concepts in the user's dictionary (or only their own); none when logged out."""
    if user_id is None:
        return query.where(False)
    if only_own_concepts:
        return query.where(Concept.user_id == user_id)
    return query.where(concept_dictionary_visible_for_user(user_id))


def concept_dictionary_visible_for_user(user_id_column):
    """SQL condition: the concept is in this user's dictionary. Their own (unless it is on a public
    topic: then that topic decides, so unfollowing a word deck takes its cards away even from the
    person who wrote them), any concept of a public topic they subscribe to (community decks), or of
    a topic they may edit (owner, or an accepted share).
    ``user_id_column`` is a user id or a column holding one."""
    on_public_topic = (
        select(ConceptTopic.concept_id)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .where(Topic.visibility == TopicVisibility.PUBLIC)
    )
    subscribed_topics_subquery = (
        select(ConceptTopic.concept_id)
        .join(Topic, ConceptTopic.topic_id == Topic.id)
        .join(
            UserTopic,
            and_(
                UserTopic.topic_id == Topic.id,
                UserTopic.user_id == user_id_column,
                UserTopic.subscribed == True,  # type: ignore  # noqa: E712
            ),
        )
        .where(Topic.visibility == TopicVisibility.PUBLIC)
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
                        UserTopic.shared == True,  # type: ignore  # noqa: E712
                        UserTopic.share_status == TopicShareStatus.ACCEPTED.value,
                    ),
                ),
            ),
        )
        .distinct()
        .subquery()
    )
    return or_(
        and_(Concept.user_id == user_id_column, Concept.id.not_in(on_public_topic)),
        Concept.id.in_(select(subscribed_topics_subquery.c.concept_id)),
        Concept.id.in_(select(editable_topics_subquery.c.concept_id)),
    )
