"""
Concept service for business logic related to concept operations.
"""
import logging
from sqlmodel import Session, select
from typing import Optional, List
from datetime import datetime, timezone
from sqlalchemy.exc import IntegrityError

from app.models.models import Concept, Lemma, UserLemma, Topic
from app.models.concept_topic import ConceptTopic
from app.services.image_service import delete_concept_image_file
from app.schemas.utils import normalize_part_of_speech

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
    is_phrase: bool = True,
) -> Concept:
    """
    Create a concept and associate it with topics.
    
    Args:
        session: Database session
        term: Concept term
        user_id: User ID creating the concept
        description: Optional concept description
        topic_ids: Optional list of topic IDs to associate
        is_phrase: Whether this is a phrase (default: True)
        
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
        is_phrase=is_phrase,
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
    part_of_speech: Optional[str] = None,
    topic_ids: Optional[List[int]] = None,
) -> Concept:
    """
    Update a concept with validation and topic management.
    
    Args:
        session: Database session
        concept_id: The concept ID to update
        user_id: User ID of the user making the update (must own the concept)
        term: Optional new term (cannot be empty if provided)
        description: Optional new description
        part_of_speech: Optional new part of speech
        topic_ids: Optional list of topic IDs to associate (replaces existing)
        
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
    
    if part_of_speech is not None:
        # Normalize part_of_speech (converts deprecated 'Saying'/'Sentence' to None)
        concept.part_of_speech = normalize_part_of_speech(part_of_speech)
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

