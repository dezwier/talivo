"""Moving a card or a deck between the words and the sentences subject.

A move changes the kind and the deck links only: lemmas and learning progress stay as they are.
Each move is planned first and the plan applied unless it is a dry run, so what the user
confirms is what happens.

Errors: PermissionError (not the user's to move), LookupError (no such card or deck),
ValueError (a level deck, or a card in one, cannot be moved, and a move never makes a level deck).
"""

from __future__ import annotations

import logging
from collections import Counter
from dataclasses import dataclass, field
from datetime import datetime, timezone
from typing import Optional

from sqlmodel import Session, select

from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import CardKind, TopicWordType
from app.models.topic import Topic
from app.models.user import User
from app.schemas.concept import KindSuggestion, SuggestionDeck
from app.schemas.kind_move import LeftDeck, MoveKindResponse
from app.services.concept_service.cefr_topics import is_level_deck, level_deck_ids
from app.services.concept_service.topic_links import deck_kind
from app.services.topic_service.shared import user_can_view_topic, user_is_first_owner

logger = logging.getLogger(__name__)


@dataclass
class _Plan:
    kind: CardKind
    deck: Optional[Topic] = None
    cards: list[Concept] = field(default_factory=list)
    unlinked: list[ConceptTopic] = field(default_factory=list)
    dropped_cards: int = 0
    # Deck id -> how many moved cards are taken out of it (the moved deck not counted).
    left: Counter = field(default_factory=Counter)


def move_card(
    session: Session, user: User, concept_id: int, kind: CardKind, *, dry_run: bool
) -> MoveKindResponse:
    """Move a card to ``kind``; it leaves all its decks. For its creator or an admin."""
    concept = session.get(Concept, concept_id)
    if concept is None:
        raise LookupError("Concept not found")
    if not (user.is_admin or concept.user_id == user.id):
        raise PermissionError("Only the card's creator can move it")
    links = session.exec(select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)).all()
    if level_deck_ids(session, [link.topic_id for link in links]):
        raise ValueError("A card in a level deck cannot be moved")
    plan = _Plan(kind)
    if concept.kind != kind:
        plan.cards.append(concept)
        plan.unlinked.extend(links)
        plan.left.update(link.topic_id for link in links)
    return _finish(session, user, plan, dry_run=dry_run)


def move_deck(
    session: Session, user: User, topic_id: int, kind: CardKind, *, dry_run: bool
) -> MoveKindResponse:
    """Move a deck to ``kind``, with the cards the mover created (every card, for an admin); the
    others only leave the deck. For its first owner or an admin."""
    deck = session.get(Topic, topic_id)
    if deck is None:
        raise LookupError("Topic not found")
    if not (user.is_admin or user_is_first_owner(session, topic_id, user.id)):
        raise PermissionError("Only the deck's creator can move it")
    if is_level_deck(deck):
        raise ValueError("A level deck cannot be moved")
    old_kind = deck_kind(deck)
    if old_kind == kind:
        return MoveKindResponse(kind=kind)
    moved = Topic(name=deck.name, visibility=deck.visibility, word_type=TopicWordType(kind.value))
    if is_level_deck(moved):
        raise ValueError(f'Rename "{deck.name}" first: a public words deck with that name is a level deck')

    plan = _Plan(kind, deck=deck)
    deck_links = session.exec(select(ConceptTopic).where(ConceptTopic.topic_id == topic_id)).all()
    for deck_link in deck_links:
        concept = session.get(Concept, deck_link.concept_id)
        links = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == deck_link.concept_id)
        ).all()
        others = {
            link.topic_id: session.get(Topic, link.topic_id) for link in links if link.topic_id != topic_id
        }
        own = user.is_admin or concept.user_id == user.id
        if not own or any(is_level_deck(other) for other in others.values()):
            plan.unlinked.append(deck_link)
            plan.dropped_cards += 1
            continue
        plan.cards.append(concept)
        for link in links:
            if link.topic_id != topic_id and deck_kind(others[link.topic_id]) == old_kind:
                plan.unlinked.append(link)
                plan.left[link.topic_id] += 1
    return _finish(session, user, plan, dry_run=dry_run)


def list_kind_suggestions(session: Session, user: User) -> list[KindSuggestion]:
    """The user's own cards the AI would put in the other kind (``lemma_service.classification``),
    each with the decks accepting takes it out of."""
    cards = session.exec(
        select(Concept)
        .where(
            Concept.user_id == user.id,
            Concept.kind_suggestion.is_not(None),
            Concept.kind_suggestion != Concept.kind,
        )
        .order_by(Concept.id)
    ).all()
    return [
        KindSuggestion(
            concept_id=card.id,
            term=card.term,
            kind=card.kind,
            suggested_kind=card.kind_suggestion,
            decks=_decks_to_leave(session, user, card.id),
        )
        for card in cards
    ]


def _decks_to_leave(session: Session, user: User, concept_id: int) -> list[SuggestionDeck]:
    """The decks ``move_card`` takes the card out of: all of them, or none when it cannot move."""
    decks = session.exec(
        select(Topic)
        .join(ConceptTopic, ConceptTopic.topic_id == Topic.id)
        .where(ConceptTopic.concept_id == concept_id)
        .order_by(Topic.id)
    ).all()
    if any(is_level_deck(deck) for deck in decks):
        return []
    return [
        SuggestionDeck(topic_id=deck.id, name=deck.name if user_can_view_topic(session, deck, user) else None)
        for deck in decks
    ]


def answer_kind_suggestions(session: Session, user: User, concept_ids: list[int], *, accept: bool) -> int:
    """Move the user's own cards as suggested, or not; the suggestion goes either way. Cards
    without one, or deleted meanwhile, are skipped. Returns how many cards moved."""
    moved = 0
    for concept_id in concept_ids:
        # Read again and locked, one by one: every move commits, and a card can go in between.
        card = session.get(Concept, concept_id, with_for_update=True, populate_existing=True)
        if card is None or card.user_id != user.id or card.kind_suggestion is None:
            continue
        suggested = CardKind(card.kind_suggestion)
        card.kind_suggestion = None
        session.add(card)
        if accept:
            try:
                moved += move_card(session, user, concept_id, suggested, dry_run=False).moved_cards
            except ValueError as error:  # a card in a level deck stays there
                logger.info("Suggested move of concept %s refused: %s", concept_id, error)
        session.commit()
    return moved


def _finish(session: Session, user: User, plan: _Plan, *, dry_run: bool) -> MoveKindResponse:
    """Describe the plan, and apply it unless this is a dry run."""
    left = [(session.get(Topic, topic_id), cards) for topic_id, cards in sorted(plan.left.items())]
    visible = [(deck, cards) for deck, cards in left if user_can_view_topic(session, deck, user)]
    response = MoveKindResponse(
        kind=plan.kind,
        moved_cards=len(plan.cards),
        dropped_cards=plan.dropped_cards,
        left_decks=[LeftDeck(topic_id=deck.id, name=deck.name, cards=cards) for deck, cards in visible],
        hidden_left_decks=len(left) - len(visible),
    )
    if dry_run:
        return response
    if plan.deck is not None:
        plan.deck.word_type = TopicWordType(plan.kind.value)
        session.add(plan.deck)
    for concept in plan.cards:
        concept.kind = plan.kind
        concept.kind_suggestion = None
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = user.id
        session.add(concept)
    for link in plan.unlinked:
        session.delete(link)
    session.commit()
    return response
