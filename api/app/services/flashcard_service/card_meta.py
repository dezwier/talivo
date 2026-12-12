"""The small line above the word on an exported card, as on the app card:
each topic with the word type (``Animals · noun``), then ``•`` and the photo's
credit or date."""
from typing import Dict, List, Optional, Sequence

from sqlmodel import Session, select

from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.topic import Topic


def topic_names_by_concept(
    session: Session, concept_ids: Sequence[int]
) -> Dict[int, List[str]]:
    """Topic names per concept, by name; one query."""
    ids = list(dict.fromkeys(int(i) for i in concept_ids))
    if not ids:
        return {}
    rows = session.exec(
        select(ConceptTopic.concept_id, Topic.name)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .where(ConceptTopic.concept_id.in_(ids))
        .order_by(ConceptTopic.concept_id, Topic.name, Topic.id)
    ).all()
    names: Dict[int, List[str]] = {}
    for concept_id, name in rows:
        name = (name or "").strip()
        if name:
            names.setdefault(int(concept_id), []).append(name)
    return names


def card_topics(topic_names: List[str], word_type: Optional[str]) -> List[str]:
    """``Topic · word type`` for each topic (the word type alone is not shown)."""
    kind = (word_type or "").strip().lower()
    return [f"{name} · {kind}" if kind else name for name in topic_names]


def card_meta_text(concept: Concept) -> Optional[str]:
    """The photo's credit, else the date it was made (dd-mm-yyyy), else nothing."""
    attribution = (concept.attribution or "").strip()
    if attribution:
        return attribution
    if concept.photo_created_at:
        return concept.photo_created_at.strftime("%d-%m-%Y")
    return None


def topic_name(session: Session, topic_id: Optional[int]) -> Optional[str]:
    """The topic's name, or None. The title card prints it only when the cards have it."""
    if topic_id is None:
        return None
    topic = session.get(Topic, int(topic_id))
    return (topic.name or "").strip() or None if topic else None
