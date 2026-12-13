"""A card's deck links."""

from __future__ import annotations

from typing import Iterable

from sqlmodel import Session, select

from app.models.concept_topic import ConceptTopic


def set_concept_topic_links(session: Session, concept_id: int, topic_ids: Iterable[int]) -> None:
    """Make the card's decks exactly ``topic_ids``. A link that stays is left as it is, so a
    card keeps its position and group in a vocab pack when its decks are edited."""
    wanted = {int(topic_id) for topic_id in topic_ids}
    existing = session.exec(select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)).all()
    for link in existing:
        if int(link.topic_id) not in wanted:
            session.delete(link)
    kept = {int(link.topic_id) for link in existing}
    for topic_id in sorted(wanted - kept):
        session.add(ConceptTopic(concept_id=concept_id, topic_id=topic_id))
