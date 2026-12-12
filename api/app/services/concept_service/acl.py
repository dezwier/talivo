"""
Authorization helpers for concepts and topics.

Edit access for a topic = the user is a UserTopic owner whose share has either
not been requested by another user, or has been ACCEPTED. Edit access for a
concept = ownership, admin, or edit access on at least one of its topics.
"""
from __future__ import annotations

from typing import List, Optional

from sqlalchemy import true
from sqlmodel import Session, select

from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import Concept, Topic, User
from app.models.user_topic import UserTopic
from app.services.filter_service.visibility import concept_dictionary_visible_for_user


def user_can_edit_topic(session: Session, topic_id: int, user_id: int) -> bool:
    """True if user has UserTopic.owner for the topic (can edit / assign concepts)."""
    return (
        session.exec(
            select(1).where(
                UserTopic.topic_id == topic_id,
                UserTopic.user_id == user_id,
                UserTopic.owner == True,  # noqa: E712
                (
                    (UserTopic.share_requested_by_user_id.is_(None))
                    | (UserTopic.share_status == TopicShareStatus.ACCEPTED.value)
                ),
            )
        ).first()
        is not None
    )


def user_can_edit_concept(session: Session, concept_id: int, user_id: int) -> bool:
    """True if user owns the concept or can edit at least one topic the concept belongs to."""
    concept = session.get(Concept, concept_id)
    if not concept:
        return False
    user = session.get(User, user_id)
    if user is not None and getattr(user, "is_admin", False):
        return True
    if concept.user_id == user_id:
        return True
    topic_ids = [
        ct.topic_id
        for ct in session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
        ).all()
    ]
    return any(user_can_edit_topic(session, tid, user_id) for tid in topic_ids)


def user_can_generate_lemma_for_concept(
    session: Session, concept_id: int, user_id: int
) -> bool:
    """True if the user may generate lemmas for a concept visible in their dictionary."""
    if user_can_edit_concept(session, concept_id, user_id):
        return True
    return (
        session.exec(
            select(1).where(
                Concept.id == concept_id,
                concept_dictionary_visible_for_user(user_id),
            )
        ).first()
        is not None
    )


# Share states in which a topic's cards may be previewed by the person it is shared with.
PREVIEW_SHARE_STATUSES = (TopicShareStatus.PENDING.value, TopicShareStatus.ACCEPTED.value)


def readable_concepts(viewer: Optional[User]):
    """SQL condition on Concept: cards the viewer may see. Those in their dictionary, and any card
    of a public topic or a topic shared with them (a preview). Admins see all; logged out, public only."""
    if viewer is not None and viewer.is_admin:
        return true()
    previewable = Topic.visibility == TopicVisibility.PUBLIC
    if viewer is not None:
        shared_with_viewer = select(UserTopic.topic_id).where(
            UserTopic.user_id == viewer.id,
            UserTopic.shared == True,  # noqa: E712
            UserTopic.share_status.in_(PREVIEW_SHARE_STATUSES),
        )
        previewable = previewable | Topic.id.in_(shared_with_viewer)
    in_previewable_topic = Concept.id.in_(
        select(ConceptTopic.concept_id).join(Topic, Topic.id == ConceptTopic.topic_id).where(previewable)
    )
    if viewer is None:
        return in_previewable_topic
    return in_previewable_topic | concept_dictionary_visible_for_user(viewer.id)


def user_can_read_concept(session: Session, concept_id: int, viewer: Optional[User]) -> bool:
    """True if the viewer may see this card (see readable_concepts)."""
    readable = select(Concept.id).where(Concept.id == concept_id, readable_concepts(viewer))
    return session.exec(readable).first() is not None


def validate_user_can_assign_to_topics(
    session: Session, topic_ids: List[int], user_id: int
) -> None:
    """Raise ``ValueError`` if user cannot assign concepts to all provided topics."""
    for topic_id in topic_ids:
        topic = session.get(Topic, topic_id)
        if not topic:
            raise ValueError(f"Topic with ID {topic_id} not found")
        if not user_can_edit_topic(session, topic_id, user_id):
            raise ValueError(
                f"Cannot assign concept to topic {topic_id} - you do not have edit access to this topic"
            )


def validate_user_owns_topics(
    session: Session, topic_ids: List[int], user_id: int
) -> None:
    """Raise ``ValueError`` if user is not the owner of all provided topics.

    Stricter than :func:`validate_user_can_assign_to_topics`: shared topics with
    ``ACCEPTED`` status do not satisfy this check.
    """
    for topic_id in topic_ids:
        topic = session.get(Topic, topic_id)
        if not topic:
            raise ValueError(f"Topic with ID {topic_id} not found")
        owner_row = session.exec(
            select(1).where(
                UserTopic.topic_id == topic_id,
                UserTopic.user_id == user_id,
                UserTopic.owner == True,  # noqa: E712
            )
        ).first()
        if not owner_row:
            raise ValueError(
                f"Cannot assign concept to topic {topic_id} - you are not an owner of this topic"
            )
