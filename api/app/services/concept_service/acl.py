"""
Authorization helpers for concepts and topics.

Edit access for a topic = the user is a UserTopic owner whose share has either
not been requested by another user, or has been ACCEPTED. Edit access for a
concept = ownership, admin, or edit access on at least one of its topics.
"""
from __future__ import annotations

from typing import List

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicShareStatus
from app.models.models import Concept, Lemma, Topic, User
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


def _normalized_language_codes(language_codes: list[str]) -> list[str]:
    return sorted(
        {
            str(code).strip().lower()
            for code in language_codes
            if str(code).strip()
        }
    )


def generated_lemma_write_denial(
    session: Session,
    concept_id: int,
    user_id: int,
    language_codes: list[str],
) -> str | None:
    """Block a non-editor from replacing a language that already has a lemma.

    Dictionary visibility is enough to fill a language that is still missing.
    Generation persists with ``replace_existing=True``, which updates an
    existing topic lemma in place and deletes its grammar breakdowns, so a
    learner who can only see the card must not be allowed to run that path.
    """
    if not user_can_generate_lemma_for_concept(session, concept_id, user_id):
        return "Concept does not belong to you"
    codes = _normalized_language_codes(language_codes)
    if not codes:
        return None
    existing = session.exec(
        select(Lemma.id).where(
            Lemma.concept_id == concept_id,
            func.lower(Lemma.language_code).in_(codes),
        )
    ).first()
    if existing is not None and not user_can_edit_concept(
        session, concept_id, user_id
    ):
        return "Cannot replace an existing lemma on a concept you cannot edit"
    return None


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
