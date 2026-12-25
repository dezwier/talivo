"""The small line above the word on an exported card, as on the app card:
each topic, then ``•`` and the photo's credit or date. The word type is on
the IPA line."""
from typing import Dict, List, Optional, Sequence

from sqlmodel import Session, select

from app.models.concept import Concept
from app.models.topic import Topic
from app.services.pack_view import pack_links


def topic_names_by_concept(
    session: Session, concept_ids: Sequence[int], language: Optional[str] = None
) -> Dict[int, List[str]]:
    """Topic names per concept, by name; one query. With a ``language``, the vocab packs as
    that language orders them (pack_view.py)."""
    ids = list(dict.fromkeys(int(i) for i in concept_ids))
    if not ids:
        return {}
    links = pack_links(language)
    rows = session.exec(
        select(links.c.concept_id, Topic.name)
        .select_from(links)
        .join(Topic, Topic.id == links.c.topic_id)
        .where(links.c.concept_id.in_(ids))
        .order_by(links.c.concept_id, Topic.name, Topic.id)
    ).all()
    names: Dict[int, List[str]] = {}
    for concept_id, name in rows:
        name = (name or "").strip()
        if name:
            names.setdefault(int(concept_id), []).append(name)
    return names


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
