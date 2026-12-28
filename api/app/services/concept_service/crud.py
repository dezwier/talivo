"""
Concept CRUD, listing, counting, and response shaping.
"""
from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Any, List, Optional

from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from sqlmodel import Session, select

from app.models.concept_topic import ConceptTopic
from app.models.enums import CardKind
from app.models.models import Concept, Topic
from app.schemas.concept import ConceptResponse
from app.services.concept_service.topic_links import (
    check_decks_match_kind,
    check_words_pack_holds_words,
    deck_kind,
    set_concept_topic_links,
)
from app.services.filter_service.queries import (
    apply_card_kinds_filter,
    apply_user_id_filter,
)
from app.services.image_service.versions import concept_image_urls
from app.utils.text_utils import ensure_description_capitalized

from .acl import (
    user_can_edit_concept,
    user_can_edit_topic,
    validate_user_can_assign_to_topics,
)
from .cefr_topics import align_concept_cefr_and_topics, keep_stored_packs
from .pack_twins import PackState, PackTwinError, check_pack_twin, pack_state

logger = logging.getLogger(__name__)

# Sentinel for "field not provided" in update (allows clearing with None).
NOT_GIVEN: Any = object()


def create_concept_with_topics(
    session: Session,
    term: str,
    user_id: int,
    description: Optional[str] = None,
    attribution: Optional[str] = None,
    topic_ids: Optional[List[int]] = None,
    photo_created_at: Optional[datetime] = None,
    kind: Optional[CardKind] = None,
) -> Concept:
    """Create a concept and associate it with topics. Without a ``kind`` the card takes that of
    its decks (sentences when it has none), and is not classified: an app version that does not
    know the kinds sent it, and its user is not to be asked about them."""
    needs_classification = kind is not None
    term_stripped = term.strip()
    if not term_stripped:
        raise ValueError("Term cannot be empty")

    if topic_ids:
        validate_user_can_assign_to_topics(session, topic_ids, user_id)
        if kind is None:
            # Decks that disagree fail the check below, as a deck of the other kind would.
            kind = deck_kind(session.get(Topic, topic_ids[0]))
        check_decks_match_kind(session, kind, topic_ids)

    # Naive UTC so daily count uses same timebase; prevents device time cheating.
    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)
    concept = Concept(
        term=term_stripped,
        description=(
            ensure_description_capitalized(description.strip()) if description else None
        ),
        attribution=attribution.strip() if attribution else None,
        user_id=user_id,
        photo_created_at=photo_created_at,
        created_at=now_utc,
        kind=kind or CardKind.SENTENCES,
        needs_classification=needs_classification,
    )

    session.add(concept)
    session.commit()
    session.refresh(concept)

    if topic_ids:
        for topic_id in topic_ids:
            concept_topic = ConceptTopic(concept_id=concept.id, topic_id=topic_id)
            session.add(concept_topic)
        align_concept_cefr_and_topics(
            session, concept, cefr_is_authoritative=False
        )
        try:
            check_words_pack_holds_words(session, concept)
            check_pack_twin(session, concept, PackState(term="", packs=frozenset()))
        except ValueError:
            session.rollback()
            session.delete(concept)
            session.commit()
            raise
        session.commit()

    logger.info(
        f"Created concept {concept.id} with {len(topic_ids) if topic_ids else 0} topics"
    )
    return concept


def update_concept_logic(
    session: Session,
    concept_id: int,
    user_id: int,
    term: Optional[str] = None,
    description: Optional[str] = None,
    attribution: Optional[str] = None,
    topic_ids: Optional[List[int]] = None,
    photo_created_at: Any = NOT_GIVEN,
) -> Concept:
    """Update a concept with validation and topic management."""
    concept = session.get(Concept, concept_id)
    if not concept:
        raise ValueError(f"Concept with id {concept_id} not found")

    if not user_can_edit_concept(session, concept_id, user_id):
        raise ValueError("Cannot update another user's concept")

    before = pack_state(session, concept)
    updated = False

    if term is not None:
        term_stripped = term.strip()
        if not term_stripped:
            raise ValueError("Term cannot be empty")
        concept.term = term_stripped
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = user_id
        updated = True

    if description is not None:
        normalized_description = description.strip() if description else None
        concept.description = (
            ensure_description_capitalized(normalized_description)
            if normalized_description
            else None
        )
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = user_id
        updated = True

    if attribution is not None:
        concept.attribution = attribution.strip() if attribution else None
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = user_id
        updated = True

    if photo_created_at is not NOT_GIVEN:
        concept.photo_created_at = (
            photo_created_at if photo_created_at is not None else None
        )
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = user_id
        updated = True

    if topic_ids is not None:
        existing_concept_topics = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
        ).all()
        existing_topic_ids = {ct.topic_id for ct in existing_concept_topics}
        requested_topic_ids = keep_stored_packs(session, existing_topic_ids, set(topic_ids))
        # Keep associations on topics the editor cannot manage (e.g. admin editing
        # a concept in another user's deck without that deck in the picker).
        preserved_topic_ids = {
            topic_id
            for topic_id in existing_topic_ids
            if not user_can_edit_topic(session, topic_id, user_id)
        }
        final_topic_ids = requested_topic_ids | preserved_topic_ids
        new_topic_ids = final_topic_ids - existing_topic_ids
        if new_topic_ids:
            validate_user_can_assign_to_topics(session, list(new_topic_ids), user_id)
        check_decks_match_kind(session, concept.kind, sorted(final_topic_ids))

        set_concept_topic_links(session, concept.id, final_topic_ids)
        align_concept_cefr_and_topics(
            session, concept, cefr_is_authoritative=False
        )
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = user_id
        updated = True

    if updated:
        try:
            check_words_pack_holds_words(session, concept)
            check_pack_twin(session, concept, before)
        except ValueError:
            session.rollback()
            raise
        try:
            session.add(concept)
            session.commit()
            session.refresh(concept)
            logger.info(f"Updated concept {concept_id}")
        except IntegrityError as e:
            session.rollback()
            raise IntegrityError(
                statement=e.statement, params=e.params, orig=e.orig
            ) from e

    return concept


def get_concept_by_id(session: Session, concept_id: int) -> Optional[Concept]:
    """Concept by primary key (or None)."""
    return session.get(Concept, concept_id)


def get_total_concept_count(
    session: Session, user_id: Optional[int] = None, kind: Optional[CardKind] = None
) -> int:
    """Total count of concepts the user has access to (same scope as dictionary).

    - With ``user_id``: owned concepts plus those reachable via subscribed
      public topics or shared private topics (UserTopic).
    - Without ``user_id`` (logged out): 0.
    - With ``kind``: only the cards of that kind.
    """
    base_query = select(Concept)
    filtered_query = apply_user_id_filter(base_query, user_id)
    if kind is not None:
        filtered_query = apply_card_kinds_filter(filtered_query, [kind])
    count_query = select(func.count()).select_from(filtered_query.subquery())
    return session.exec(count_query).one()


def populate_concept_topic_ids(concept: Concept, session: Session) -> List[int]:
    """Topic ids associated with a concept (via ConceptTopic)."""
    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
    ).all()
    return [ct.topic_id for ct in concept_topics]


def create_concept_response(
    concept: Concept,
    session: Session,
    topic_ids: Optional[List[int]] = None,
    *,
    image_order: Optional[List[str]] = None,
    image_urls: Optional[dict[int, str]] = None,
) -> ConceptResponse:
    """Build a ``ConceptResponse`` with topic_ids populated.

    If ``topic_ids`` is supplied (e.g. preloaded by the caller for paginated
    lists) we skip the per-concept query. The image is the version of ``image_order``'s
    models (the user's pick; None: newest), or taken from preloaded ``image_urls``.
    """
    if topic_ids is None:
        topic_ids = populate_concept_topic_ids(concept, session)
    if image_urls is None:
        image_urls = concept_image_urls(session, [concept.id], image_order)
    concept_dict = ConceptResponse.model_validate(concept).model_dump()
    concept_dict["image_url"] = image_urls.get(concept.id)
    concept_dict["image_path_1"] = concept_dict["image_url"]
    concept_dict["topic_ids"] = topic_ids
    return ConceptResponse(**concept_dict)


