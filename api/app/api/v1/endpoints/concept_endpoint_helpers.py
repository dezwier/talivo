"""
Helper functions for concept endpoints.
Extracted from concepts.py to reduce file size and improve maintainability.
"""
from sqlmodel import Session, select
from typing import List, Optional
from app.models.models import Concept
from app.models.concept_topic import ConceptTopic
from app.schemas.concept import ConceptResponse


def populate_concept_topic_ids(concept: Concept, session: Session) -> List[int]:
    """Helper function to get topic_ids for a concept from ConceptTopic table."""
    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)
    ).all()
    return [ct.topic_id for ct in concept_topics]


def create_concept_response(concept: Concept, session: Session, topic_ids: Optional[List[int]] = None) -> ConceptResponse:
    """Helper function to create ConceptResponse with populated topic_ids.
    
    Args:
        concept: The concept object
        session: Database session (only used if topic_ids not provided)
        topic_ids: Optional list of topic IDs to use directly (avoids database query)
    """
    # Use provided topic_ids if available, otherwise query from database
    if topic_ids is None:
        topic_ids = populate_concept_topic_ids(concept, session)
    concept_dict = ConceptResponse.model_validate(concept).model_dump()
    concept_dict['topic_ids'] = topic_ids
    # Note: topics list is not included in ConceptResponse, only topic_ids
    # The frontend will need to fetch topic details separately if needed
    return ConceptResponse(**concept_dict)
