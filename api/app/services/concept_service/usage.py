"""Who else uses a card: what decides whether deleting someone's cards would take them from others.

A card is in use by others when another learner has progress on it, or when it sits in a deck
someone else can see (a public deck, or one another user owns or follows).
"""
from __future__ import annotations

from collections.abc import Collection

from sqlmodel import Session, select

from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.lemma import Lemma
from app.models.topic import Topic
from app.models.user_lemma_script import UserLemmaScript
from app.models.user_topic import UserTopic


def learned_by_others(session: Session, concept_ids: Collection[int], user_id: int) -> set[int]:
    """The cards among ``concept_ids`` that another user has progress on."""
    if not concept_ids:
        return set()
    rows = session.exec(
        select(Lemma.concept_id)
        .join(UserLemmaScript, UserLemmaScript.lemma_id == Lemma.id)  # type: ignore[arg-type]
        .where(
            Lemma.concept_id.in_(list(concept_ids)),  # type: ignore[attr-defined]
            UserLemmaScript.user_id != user_id,
        )
        .distinct()
    ).all()
    return set(rows)


def in_decks_seen_by_others(session: Session, concept_ids: Collection[int], user_id: int) -> set[int]:
    """The cards among ``concept_ids`` in a public deck, or in a deck another user owns or follows."""
    if not concept_ids:
        return set()
    others = select(UserTopic.topic_id).where(UserTopic.user_id != user_id)
    rows = session.exec(
        select(ConceptTopic.concept_id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)  # type: ignore[arg-type]
        .where(
            ConceptTopic.concept_id.in_(list(concept_ids)),  # type: ignore[attr-defined]
            (Topic.visibility == TopicVisibility.PUBLIC.value)
            | ConceptTopic.topic_id.in_(others),  # type: ignore[attr-defined]
        )
        .distinct()
    ).all()
    return set(rows)


def in_other_decks(session: Session, concept_ids: Collection[int], topic_id: int) -> set[int]:
    """The cards among ``concept_ids`` that are also in a deck other than ``topic_id``."""
    if not concept_ids:
        return set()
    rows = session.exec(
        select(ConceptTopic.concept_id)
        .where(
            ConceptTopic.concept_id.in_(list(concept_ids)),  # type: ignore[attr-defined]
            ConceptTopic.topic_id != topic_id,
        )
        .distinct()
    ).all()
    return set(rows)


def cards_to_delete_with_deck(
    session: Session, concept_ids: Collection[int], topic_id: int, user_id: int
) -> list[int]:
    """Of a deck's cards, those deleting the deck "with its cards" may delete: the user's own,
    in no other deck, and learned by nobody else. The others only lose the deck."""
    own = set(
        session.exec(
            select(Concept.id).where(
                Concept.id.in_(list(concept_ids)),  # type: ignore[union-attr]
                Concept.user_id == user_id,
            )
        ).all()
    )
    keep = in_other_decks(session, own, topic_id) | learned_by_others(session, own, user_id)
    return sorted(cid for cid in own if cid is not None and cid not in keep)
