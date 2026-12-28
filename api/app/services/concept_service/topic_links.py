"""A card's deck links."""

from __future__ import annotations

from typing import Iterable

from sqlmodel import Session, select

from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import CardKind
from app.models.topic import Topic
from app.services.concept_service.cefr_topics import level_deck_ids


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


def deck_kind(topic: Topic) -> CardKind:
    """The kind of cards a deck holds; a deck without one is a sentences deck."""
    return CardKind(topic.word_type or CardKind.SENTENCES)


def check_decks_match_kind(session: Session, kind: CardKind, topic_ids: Iterable[int]) -> None:
    """A deck holds one kind of card: refuse a deck of the other kind. Raises ValueError."""
    card_kind = CardKind(kind)
    for topic_id in topic_ids:
        topic = session.get(Topic, topic_id)
        if topic is not None and deck_kind(topic) != card_kind:
            raise ValueError(
                f'A {card_kind.value} card cannot be in the {deck_kind(topic).value} deck "{topic.name}"'
            )


def check_words_pack_holds_words(session: Session, concept: Concept) -> None:
    """A card with a word type is a word, one without is a sentence, and a level pack holds words
    only: refuse a sentence there. A user's own words deck takes any card. Raises ValueError."""
    if (concept.word_type or "").strip():
        return
    session.flush()
    linked = session.exec(select(ConceptTopic.topic_id).where(ConceptTopic.concept_id == concept.id)).all()
    packs = level_deck_ids(session, linked)
    if packs:
        pack = session.get(Topic, min(packs))
        raise ValueError(
            f'"{concept.term}" has no word type, so it is a sentence: it cannot be in the words pack {pack.name}'
        )
