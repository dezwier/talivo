"""
Concept service for business logic related to concept operations.
"""
import logging
from sqlmodel import Session, select
from typing import Optional, List, Tuple, Any
from datetime import datetime, timezone
from sqlalchemy.exc import IntegrityError

from app.models.models import Concept, Lemma, UserLemma, Topic

# Sentinel for "field not provided" in update (allows clearing with None)
NOT_GIVEN: Any = object()
from app.models.concept_topic import ConceptTopic
from app.services.image_service import delete_concept_image_file
from app.schemas.concept import ConceptResponse

logger = logging.getLogger(__name__)


def delete_concept_and_associated_resources(
    session: Session,
    concept_id: int
) -> None:
    """
    Delete a concept and all its associated resources.
    
    This function deletes:
    - All ConceptTopic records for this concept
    - All UserLemmas that reference lemmas for this concept
    - All Lemmas for this concept
    - The concept's image file (if it exists)
    - The Concept itself
    
    Args:
        session: Database session
        concept_id: The concept ID to delete
        
    Raises:
        ValueError: If concept not found
    """
    concept = session.get(Concept, concept_id)
    if not concept:
        raise ValueError(f"Concept with id {concept_id} not found")
    
    # Delete concept's image file if it exists
    if concept.image_url:
        delete_concept_image_file(concept.image_url)
    
    # Delete all ConceptTopic records for this concept
    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
    ).all()
    for concept_topic in concept_topics:
        session.delete(concept_topic)
    
    # Get all lemmas for this concept
    lemmas = session.exec(
        select(Lemma).where(Lemma.concept_id == concept_id)
    ).all()
    
    # Delete all UserLemmas that reference these lemmas
    lemma_ids = [lemma.id for lemma in lemmas]
    if lemma_ids:
        user_lemmas = session.exec(
            select(UserLemma).where(UserLemma.lemma_id.in_(lemma_ids))  # type: ignore
        ).all()
        for user_lemma in user_lemmas:
            session.delete(user_lemma)
    
    # Delete all lemmas
    for lemma in lemmas:
        session.delete(lemma)
    
    # Delete the concept
    session.delete(concept)
    
    session.commit()
    logger.info(f"Deleted concept {concept_id} and all associated resources")


def validate_user_owns_topics(session: Session, topic_ids: List[int], user_id: int) -> None:
    """
    Validate that a user owns all provided topics.
    
    Args:
        session: Database session
        topic_ids: List of topic IDs to validate
        user_id: User ID to check ownership against
        
    Raises:
        ValueError: If any topic is not found or user doesn't own it
    """
    for topic_id in topic_ids:
        topic = session.get(Topic, topic_id)
        if not topic:
            raise ValueError(f"Topic with ID {topic_id} not found")
        if topic.created_by_user_id != user_id:
            raise ValueError(f"Cannot assign concept to topic {topic_id} - you are not the creator of this topic")


def create_concept_with_topics(
    session: Session,
    term: str,
    user_id: int,
    description: Optional[str] = None,
    topic_ids: Optional[List[int]] = None,
    photo_created_at: Optional[datetime] = None,
    latitude: Optional[float] = None,
    longitude: Optional[float] = None,
) -> Concept:
    """
    Create a concept and associate it with topics.

    Args:
        session: Database session
        term: Concept term
        user_id: User ID creating the concept
        description: Optional concept description
        topic_ids: Optional list of topic IDs to associate
        photo_created_at: Optional photo timestamp (e.g. from EXIF)
        latitude: Optional latitude
        longitude: Optional longitude

    Returns:
        The created Concept

    Raises:
        ValueError: If validation fails
        IntegrityError: If database constraint violation occurs
    """
    # Validate term is not empty
    term_stripped = term.strip()
    if not term_stripped:
        raise ValueError("Term cannot be empty")

    # Validate that user owns all provided topics
    if topic_ids:
        validate_user_owns_topics(session, topic_ids, user_id)

    # Create concept
    concept = Concept(
        term=term_stripped,
        description=description.strip() if description else None,
        user_id=user_id,
        photo_created_at=photo_created_at,
        latitude=latitude,
        longitude=longitude,
        created_at=datetime.now(timezone.utc)
    )
    
    session.add(concept)
    session.commit()
    session.refresh(concept)
    
    # Create ConceptTopic entries if topic_ids provided
    if topic_ids:
        for topic_id in topic_ids:
            concept_topic = ConceptTopic(concept_id=concept.id, topic_id=topic_id)
            session.add(concept_topic)
        session.commit()
    
    logger.info(f"Created concept {concept.id} with {len(topic_ids) if topic_ids else 0} topics")
    return concept


def update_concept_logic(
    session: Session,
    concept_id: int,
    user_id: int,
    term: Optional[str] = None,
    description: Optional[str] = None,
    topic_ids: Optional[List[int]] = None,
    photo_created_at: Any = NOT_GIVEN,
    latitude: Any = NOT_GIVEN,
    longitude: Any = NOT_GIVEN,
) -> Concept:
    """
    Update a concept with validation and topic management.

    Args:
        session: Database session
        concept_id: The concept ID to update
        user_id: User ID of the user making the update (must own the concept)
        term: Optional new term (cannot be empty if provided)
        description: Optional new description
        topic_ids: Optional list of topic IDs to associate (replaces existing)
        photo_created_at: Optional photo timestamp
        latitude: Optional latitude
        longitude: Optional longitude

    Returns:
        The updated Concept

    Raises:
        ValueError: If validation fails (concept not found, user doesn't own it, etc.)
        IntegrityError: If database constraint violation occurs
    """
    # Get the concept
    concept = session.get(Concept, concept_id)
    if not concept:
        raise ValueError(f"Concept with id {concept_id} not found")
    
    # Verify user owns the concept - only the creator can edit
    if concept.user_id != user_id:
        raise ValueError("Cannot update another user's concept")
    
    # Track if any updates were made
    updated = False
    
    # Update fields if provided
    if term is not None:
        term_stripped = term.strip()
        if not term_stripped:
            raise ValueError("Term cannot be empty")
        concept.term = term_stripped
        concept.updated_at = datetime.now(timezone.utc)
        updated = True
    
    if description is not None:
        concept.description = description.strip() if description else None
        concept.updated_at = datetime.now(timezone.utc)
        updated = True

    if photo_created_at is not NOT_GIVEN:
        concept.photo_created_at = photo_created_at if photo_created_at is not None else None
        concept.updated_at = datetime.now(timezone.utc)
        updated = True

    if latitude is not NOT_GIVEN:
        concept.latitude = latitude if latitude is not None else None
        concept.updated_at = datetime.now(timezone.utc)
        updated = True

    if longitude is not NOT_GIVEN:
        concept.longitude = longitude if longitude is not None else None
        concept.updated_at = datetime.now(timezone.utc)
        updated = True

    # Handle topic_ids update
    if topic_ids is not None:
        # Validate that user owns all provided topics
        if topic_ids:
            validate_user_owns_topics(session, topic_ids, user_id)
        
        # Delete existing ConceptTopic entries for this concept
        existing_concept_topics = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
        ).all()
        for ct in existing_concept_topics:
            session.delete(ct)
        
        # Create new ConceptTopic entries
        if topic_ids:
            for topic_id in topic_ids:
                concept_topic = ConceptTopic(concept_id=concept.id, topic_id=topic_id)
                session.add(concept_topic)
        concept.updated_at = datetime.now(timezone.utc)
        updated = True
    
    # Only commit if there were actual updates
    if updated:
        try:
            session.add(concept)
            session.commit()
            session.refresh(concept)
            logger.info(f"Updated concept {concept_id}")
        except IntegrityError as e:
            session.rollback()
            raise IntegrityError(
                statement=e.statement,
                params=e.params,
                orig=e.orig
            ) from e
    
    return concept


def get_concepts_paginated(
    session: Session,
    skip: int = 0,
    limit: int = 100
) -> List[Concept]:
    """
    Get all concepts with pagination.
    
    Args:
        session: Database session
        skip: Number of concepts to skip
        limit: Maximum number of concepts to return
    
    Returns:
        List of concepts ordered by created_at descending
    """
    return session.exec(
        select(Concept).offset(skip).limit(limit).order_by(Concept.created_at.desc())  # type: ignore[attr-defined]
    ).all()


def get_concept_by_id(
    session: Session,
    concept_id: int
) -> Optional[Concept]:
    """
    Get a concept by ID.
    
    Args:
        session: Database session
        concept_id: The concept ID
    
    Returns:
        The concept if found, None otherwise
    """
    return session.get(Concept, concept_id)


def get_concepts_by_term(
    session: Session,
    term: str
) -> List[Concept]:
    """
    Get all concepts that match the given term (case-insensitive partial matching).
    
    Args:
        session: Database session
        term: The term to search for
    
    Returns:
        List of concepts matching the term, ordered by created_at descending
    """
    search_term = term.strip()
    return session.exec(
        select(Concept).where(
            Concept.term.isnot(None),  # type: ignore[attr-defined]
            Concept.term.ilike(f"%{search_term}%")  # type: ignore[attr-defined]
        ).order_by(Concept.created_at.desc())  # type: ignore[attr-defined]
    ).all()


def get_total_concept_count(
    session: Session,
    user_id: Optional[int] = None
) -> int:
    """
    Get the total count of concepts visible to the user.
    - If user_id is provided: counts public concepts (user_id IS NULL) AND user's concepts
    - If user_id is None: counts only public concepts (user_id IS NULL)
    
    Args:
        session: Database session
        user_id: Optional user ID
    
    Returns:
        Total count of concepts visible to the user
    """
    from sqlalchemy import func, or_
    query = select(func.count(Concept.id))
    
    if user_id is not None:
        # Count public concepts (user_id IS NULL) OR concepts belonging to this user
        query = query.where(
            or_(
                Concept.user_id.is_(None),
                Concept.user_id == user_id
            )
        )
    else:
        # When logged out, count only public concepts (user_id IS NULL)
        query = query.where(Concept.user_id.is_(None))
    
    return session.exec(query).one()


def get_concept_count_with_lemmas_for_languages(
    session: Session,
    language_codes: List[str]
) -> int:
    """
    Get the count of concepts that have lemmas with terms for all of the given languages.
    
    Args:
        session: Database session
        language_codes: List of language codes (e.g., ["en", "fr", "es"])
    
    Returns:
        Count of concepts that have lemmas with terms for all specified languages
    """
    # Get all lemmas with terms, filtered by the specified languages
    all_lemmas = session.exec(
        select(Lemma).where(
            Lemma.language_code.in_(language_codes),
            Lemma.term.isnot(None),
            Lemma.term != ""
        )
    ).all()
    
    # Group lemmas by concept_id and language_code
    concept_lemmas_map = {}
    for lemma in all_lemmas:
        if lemma.concept_id not in concept_lemmas_map:
            concept_lemmas_map[lemma.concept_id] = {}
        concept_lemmas_map[lemma.concept_id][lemma.language_code] = lemma
    
    # Count concepts that have lemmas for all specified languages
    count = 0
    for concept_id, lang_lemmas in concept_lemmas_map.items():
        # Check if this concept has lemmas for all specified languages
        has_all_lemmas = True
        for lang_code in language_codes:
            if lang_code not in lang_lemmas:
                has_all_lemmas = False
                break
            lemma = lang_lemmas[lang_code]
            if not lemma.term or not lemma.term.strip():
                has_all_lemmas = False
                break
        if has_all_lemmas:
            count += 1
    
    return count


def get_concepts_with_missing_languages_data(
    session: Session,
    concept_query,
    language_codes: List[str]
) -> Tuple[List[Concept], dict]:
    """
    Get concepts and their lemmas for missing languages analysis.
    
    Args:
        session: Database session
        concept_query: Pre-built query for concepts (with filters applied)
        language_codes: List of language codes to check
    
    Returns:
        Tuple of (list of concepts, dict mapping concept_id to dict of language_code to lemma)
    """
    from sqlalchemy import func
    
    # Get all concepts with filters applied (no pagination)
    all_concepts = session.exec(
        concept_query.order_by(func.lower(Concept.term).asc())
    ).all()
    
    # Get all lemmas for the specified languages
    lemmas = session.exec(
        select(Lemma).where(Lemma.language_code.in_(language_codes))
    ).all()
    
    # Group lemmas by concept_id and language_code, storing the full lemma object
    concept_lemmas_map = {}
    for lemma in lemmas:
        if lemma.concept_id not in concept_lemmas_map:
            concept_lemmas_map[lemma.concept_id] = {}
        concept_lemmas_map[lemma.concept_id][lemma.language_code.lower()] = lemma
    
    return all_concepts, concept_lemmas_map


def populate_concept_topic_ids(concept: Concept, session: Session) -> List[int]:
    """Helper function to get topic_ids for a concept from ConceptTopic table.
    
    Args:
        concept: The concept object
        session: Database session
        
    Returns:
        List of topic IDs associated with the concept
    """
    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
    ).all()
    return [ct.topic_id for ct in concept_topics]


def create_concept_response(concept: Concept, session: Session, topic_ids: Optional[List[int]] = None) -> ConceptResponse:
    """Create ConceptResponse with populated topic_ids.
    
    Args:
        concept: The concept object
        session: Database session (only used if topic_ids not provided)
        topic_ids: Optional list of topic IDs to use directly (avoids database query)
        
    Returns:
        ConceptResponse with topic_ids populated
    """
    # Use provided topic_ids if available, otherwise query from database
    if topic_ids is None:
        topic_ids = populate_concept_topic_ids(concept, session)
    concept_dict = ConceptResponse.model_validate(concept).model_dump()
    concept_dict['topic_ids'] = topic_ids
    # Note: topics list is not included in ConceptResponse, only topic_ids
    # The frontend will need to fetch topic details separately if needed
    return ConceptResponse(**concept_dict)

