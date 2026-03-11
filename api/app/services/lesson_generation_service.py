"""
Lesson generation service for creating lessons with concepts and lemmas.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from sqlmodel import Session, select
from sqlalchemy import func, and_
from typing import Optional
from datetime import datetime
import logging
import random

from app.models.models import Concept, Lemma, UserLemma, User
from app.schemas.lemma import NewCardsResponse, ConceptWithLemmas, LemmaResponse
from app.utils.text_utils import ensure_capitalized
from app.services.lemma_service import validate_language_codes
from app.schemas.filter import FilterConfig
from app.services.filter_service import (
    build_filtered_query,
    apply_user_id_filter,
)
from app.services.image_service import get_concept_image_url

logger = logging.getLogger(__name__)


def generate_lesson_concepts(
    session: Session,
    user_id: int,
    language: str,  # Learning language
    native_language: Optional[str] = None,  # Native language (optional, will use user's if not provided)
    max_n: Optional[int] = None,  # Randomly select n concepts to return
    filter_config: Optional[FilterConfig] = None,  # Filter configuration
    include_with_user_lemma: bool = False,  # Include concepts that have a user lemma for the user
    include_without_user_lemma: bool = True,  # Include concepts that don't have a user lemma for the user
    concept_id: Optional[int] = None,  # Optional fixed concept ID for single-card lesson
) -> NewCardsResponse:
    """
    Generate lesson concepts based on filters and user_lemma inclusion criteria.
    
    Filters concepts using the same parameters as the dictionary endpoint.
    Only returns concepts that have lemmas in both native and learning languages.
    Returns concepts with both learning and native language lemmas coupled together.
    
    Args:
        session: Database session
        user_id: The user ID (required)
        language: Learning language code (required)
        native_language: Native language code (optional, will use user's native language if not provided)
        max_n: Optional maximum number of concepts to randomly return. If not provided, returns all matching concepts.
        filter_config: FilterConfig object with filter parameters
        include_with_user_lemma: Include concepts that have a user lemma for the user
        include_without_user_lemma: Include concepts that don't have a user lemma for the user
    
    Returns:
        NewCardsResponse containing concepts with both native and learning language lemmas
    """
    learning_language_code = language.lower()
    
    # Validate learning language code exists
    validate_language_codes(session, [learning_language_code])
    
    # Get user to retrieve native language if not provided
    user = session.get(User, user_id)
    if not user:
        from fastapi import HTTPException, status
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found"
        )
    
    # Use provided native_language or fall back to user's native language
    native_language_code = (native_language or user.lang_native).lower()
    
    # Validate native language code exists
    validate_language_codes(session, [native_language_code])
    
    # Validate max_n if provided
    if max_n is not None and max_n < 1:
        from fastapi import HTTPException, status
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="max_n must be >= 1"
        )
    
    # Validate that at least one inclusion parameter is True
    if not include_with_user_lemma and not include_without_user_lemma:
        from fastapi import HTTPException, status
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one of include_with_user_lemma or include_without_user_lemma must be True"
        )
    
    # Set visible_languages to [native_language, learning_language] for filtering
    visible_language_codes = [native_language_code, learning_language_code]

    # Update filter_config with visible_languages if provided
    if filter_config is None:
        filter_config = FilterConfig(user_id=user_id)

    # Override visible_languages in filter_config to use native and learning languages
    filter_config.visible_languages = ",".join(visible_language_codes)

    # Count 0: Total concepts visible to user (before topic/other filtering)
    base_visibility_query = apply_user_id_filter(select(Concept), user_id)
    total_concepts_count = session.exec(
        select(func.count()).select_from(base_visibility_query.subquery())
    ).one()

    # Log filter parameters for debugging
    logger.info(
        "generate_lesson_concepts: user_id=%s, language=%s, topic_ids=%s, include_without_topic=%s, include_with_user_lemma=%s, include_without_user_lemma=%s",
        user_id, learning_language_code, filter_config.topic_ids, filter_config.include_without_topic, include_with_user_lemma, include_without_user_lemma
    )

    # Build filtered query using filter service
    concept_query = build_filtered_query(filter_config)
    
    # Execute query to get filtered concepts
    filtered_concepts = session.exec(concept_query).all()
    
    # Deduplicate concepts by ID (in case join created duplicates)
    seen_concept_ids = set()
    unique_concepts = []
    for concept in filtered_concepts:
        if concept.id not in seen_concept_ids:
            seen_concept_ids.add(concept.id)
            unique_concepts.append(concept)
    filtered_concepts = unique_concepts

    if concept_id is not None:
        filtered_concepts = [concept for concept in filtered_concepts if concept.id == concept_id]
    
    concept_ids = [c.id for c in filtered_concepts]
    
    # Count 1: Concepts after dictionary filtering
    filtered_concepts_count = len(filtered_concepts)
    logger.info("After dictionary filtering: %s concepts found", filtered_concepts_count)
    
    if not concept_ids:
        return NewCardsResponse(
            concepts=[],
            native_language=user.lang_native,
            total_concepts_count=total_concepts_count,
            filtered_concepts_count=filtered_concepts_count,
            concepts_with_both_languages_count=0,
            concepts_without_cards_count=0
        )
    
    # Get lemmas for these concepts in both native and learning languages
    lemmas_query = (
        select(Lemma)
        .where(
            Lemma.concept_id.in_(concept_ids),  # type: ignore[attr-defined]
            Lemma.language_code.in_([native_language_code, learning_language_code]),
            Lemma.term.isnot(None),
            Lemma.term != ""
        )
    )
    all_lemmas = session.exec(lemmas_query).all()
    
    # Group lemmas by concept_id and language_code
    concept_lemmas_map = {}
    for lemma in all_lemmas:
        if lemma.concept_id not in concept_lemmas_map:
            concept_lemmas_map[lemma.concept_id] = {}
        concept_lemmas_map[lemma.concept_id][lemma.language_code] = lemma
    
    # Filter to concepts that have lemmas in both languages
    concepts_with_both_languages = []
    for concept in filtered_concepts:
        lemmas = concept_lemmas_map.get(concept.id, {})
        if native_language_code in lemmas and learning_language_code in lemmas:
            concepts_with_both_languages.append(concept)
    
    # Count 2: Concepts with lemmas in both languages
    concepts_with_both_languages_count = len(concepts_with_both_languages)
    logger.info("Concepts with lemmas in both languages: %s", concepts_with_both_languages_count)
    
    if not concepts_with_both_languages:
        return NewCardsResponse(
            concepts=[],
            native_language=user.lang_native,
            total_concepts_count=total_concepts_count,
            filtered_concepts_count=filtered_concepts_count,
            concepts_with_both_languages_count=concepts_with_both_languages_count,
            concepts_without_cards_count=0
        )
    
    # Get learning language lemmas for concepts with both languages
    learning_concept_ids = [c.id for c in concepts_with_both_languages]
    
    # Build queries for lemmas with and without user_lemma based on parameters
    learning_lemmas_without = []
    learning_lemmas_with = []
    
    if include_without_user_lemma:
        # Query for lemmas WITHOUT user_lemma
        learning_lemmas_query_without = (
            select(Lemma)
            .outerjoin(
                UserLemma,
                and_(
                    UserLemma.lemma_id == Lemma.id,
                    UserLemma.user_id == user_id
                )
            )
            .where(
                Lemma.concept_id.in_(learning_concept_ids),  # type: ignore[attr-defined]
                Lemma.language_code == learning_language_code,
                Lemma.term.isnot(None),
                Lemma.term != "",
                UserLemma.id.is_(None)  # type: ignore[attr-defined] # No user_lemma exists for this user
            )
        )
        learning_lemmas_without = session.exec(learning_lemmas_query_without).all()
    
    if include_with_user_lemma:
        # Query for lemmas WITH user_lemma, also get UserLemma data for prioritization
        learning_lemmas_query_with = (
            select(Lemma, UserLemma)
            .join(
                UserLemma,
                and_(
                    UserLemma.lemma_id == Lemma.id,
                    UserLemma.user_id == user_id
                )
            )
            .where(
                Lemma.concept_id.in_(learning_concept_ids),  # type: ignore[attr-defined]
                Lemma.language_code == learning_language_code,
                Lemma.term.isnot(None),
                Lemma.term != ""
            )
        )
        learning_lemmas_with_results = session.exec(learning_lemmas_query_with).all()
        # Extract just the Lemma objects for now
        learning_lemmas_with = [result[0] for result in learning_lemmas_with_results]
        # Store (lemma, user_lemma) tuples for prioritization
        learning_lemmas_with_user_data = [(result[0], result[1]) for result in learning_lemmas_with_results]
    else:
        learning_lemmas_with_user_data = []
    
    # Combine learning lemmas from both queries
    learning_lemmas = list(learning_lemmas_without) + list(learning_lemmas_with)
    
    # Get unique concept IDs from learning lemmas
    eligible_concept_ids = list({lemma.concept_id for lemma in learning_lemmas})
    
    # Count 3: Concepts matching user_lemma criteria
    concepts_without_cards_count = len(eligible_concept_ids)
    logger.info("Concepts matching user_lemma criteria: %s", concepts_without_cards_count)
    
    # Initialize final_due_concept_ids to empty list (will be populated if due concepts are found)
    final_due_concept_ids: list = []
    due_cards_count = 0  # Total count of due cards (before limiting by max_n)
    concept_bin_map: Optional[dict] = None  # concept_id -> max leitner_bin (learned cards only)
    
    # Calculate due cards count whenever we're looking for learned cards
    if include_with_user_lemma and learning_lemmas_with_user_data:
        current_time = datetime.utcnow()
        
        # Get concept IDs with their user_lemma data (next_review_at and leitner_bin)
        concept_user_lemma_map = {}
        for lemma, user_lemma in learning_lemmas_with_user_data:
            concept_id = lemma.concept_id
            if concept_id not in concept_user_lemma_map:
                concept_user_lemma_map[concept_id] = []
            concept_user_lemma_map[concept_id].append((user_lemma.next_review_at, user_lemma.leitner_bin))
        
        # Map each concept to its max leitner_bin (for bin-based exercise selection in review lessons)
        concept_bin_map = {}
        for cid, data in concept_user_lemma_map.items():
            bins = [leb for (_, leb) in data if leb is not None]
            concept_bin_map[cid] = max(bins) if bins else 0
        
        # Find concepts with due cards (next_review_at < current_time)
        due_concept_ids = []
        for concept_id, user_lemma_data_list in concept_user_lemma_map.items():
            # Check if any user_lemma for this concept is due
            # Find the highest bin among due user_lemmas for this concept
            max_bin_for_concept = None
            for next_review_at, leitner_bin in user_lemma_data_list:
                if next_review_at is not None and next_review_at < current_time:
                    if max_bin_for_concept is None or leitner_bin > max_bin_for_concept:
                        max_bin_for_concept = leitner_bin
            
            # If this concept has any due cards, add it with the highest bin
            if max_bin_for_concept is not None:
                due_concept_ids.append((concept_id, max_bin_for_concept))
        
        if due_concept_ids:
            # Sort by leitner_bin DESC (higher bins first)
            due_concept_ids.sort(key=lambda x: x[1], reverse=True)
            prioritized_concept_ids = [concept_id for concept_id, _ in due_concept_ids]
            
            # Store total count of due cards before limiting
            due_cards_count = len(prioritized_concept_ids)
            
            # NEW APPROACH: Use ONLY due cards (up to max_n if provided)
            # Always prioritize due cards when they exist
            if max_n is not None:
                # Take up to max_n from prioritized list
                selected_concept_ids = prioritized_concept_ids[:max_n]
            else:
                # No limit, use all due cards
                selected_concept_ids = prioritized_concept_ids
            
            # All selected concepts are due
            final_due_concept_ids = selected_concept_ids.copy()
            
            eligible_concept_ids = selected_concept_ids
            logger.info(
                "Selected %s due cards (out of %s available due cards, max_n=%s)",
                len(selected_concept_ids),
                len(prioritized_concept_ids),
                max_n
            )
        else:
            # No due cards
            due_cards_count = 0
            if max_n is not None and len(eligible_concept_ids) > max_n:
                # Choose randomly from all learned cards
                eligible_concept_ids = random.sample(eligible_concept_ids, max_n)
                logger.info("No due cards found, randomly selected %s concepts", len(eligible_concept_ids))
            else:
                logger.info("No due cards found, using all %s eligible concepts", len(eligible_concept_ids))
    elif max_n is not None and len(eligible_concept_ids) > max_n:
        # Randomly select n concepts if max_n is provided (for non-learned cards or when include_with_user_lemma is False)
        eligible_concept_ids = random.sample(eligible_concept_ids, max_n)
    
    # Filter learning lemmas to only those from selected concepts
    selected_concept_ids = set(eligible_concept_ids)
    learning_lemmas = [lemma for lemma in learning_lemmas if lemma.concept_id in selected_concept_ids]
    
    # Get native language lemmas for the selected concepts
    native_lemmas_query = (
        select(Lemma)
        .where(
            Lemma.concept_id.in_(eligible_concept_ids),  # type: ignore[attr-defined]
            Lemma.language_code == native_language_code,
            Lemma.term.isnot(None),
            Lemma.term != ""
        )
    )
    native_lemmas = session.exec(native_lemmas_query).all()
    
    # Create maps for quick lookup
    native_lemma_map = {lemma.concept_id: lemma for lemma in native_lemmas}
    concept_map = {concept.id: concept for concept in concepts_with_both_languages if concept.id in selected_concept_ids}
    
    # Build response - each item is a concept with both lemmas
    concept_responses = []
    for learning_lemma in learning_lemmas:
        # Create learning language lemma response
        learning_lemma_response = LemmaResponse(
            id=learning_lemma.id,
            concept_id=learning_lemma.concept_id,
            language_code=learning_lemma.language_code,
            translation=ensure_capitalized(learning_lemma.term),
            description=learning_lemma.description,
            ipa=learning_lemma.ipa,
            notes=learning_lemma.notes
        )
        
        # Get native language lemma (should always exist since we filtered for both languages)
        native_lemma = native_lemma_map.get(learning_lemma.concept_id)
        native_lemma_response = None
        if native_lemma:
            native_lemma_response = LemmaResponse(
                id=native_lemma.id,
                concept_id=native_lemma.concept_id,
                language_code=native_lemma.language_code,
                translation=ensure_capitalized(native_lemma.term),
                description=native_lemma.description,
                ipa=native_lemma.ipa,
                notes=native_lemma.notes
            )
        
        # Get concept image URL (generated on the fly from concept id)
        concept = concept_map.get(learning_lemma.concept_id)
        image_url = get_concept_image_url(concept.id) if concept else None
        
        # Create concept with both lemmas (include leitner_bin for learned cards so review lessons can pick exercise by bin)
        leitner_bin = None
        if concept_bin_map is not None:
            leitner_bin = concept_bin_map.get(learning_lemma.concept_id)
        
        concept_responses.append(
            ConceptWithLemmas(
                concept_id=learning_lemma.concept_id,
                learning_lemma=learning_lemma_response,
                native_lemma=native_lemma_response,
                image_url=image_url,
                leitner_bin=leitner_bin,
            )
        )
    
    return NewCardsResponse(
        concepts=concept_responses,
        native_language=user.lang_native,
        total_concepts_count=total_concepts_count,
        filtered_concepts_count=filtered_concepts_count,
        concepts_with_both_languages_count=concepts_with_both_languages_count,
        concepts_without_cards_count=concepts_without_cards_count,
        due_concept_ids=final_due_concept_ids if final_due_concept_ids else None,
        due_cards_count=due_cards_count
    )


def get_due_cards_count(session: Session, user_id: int) -> int:
    """Return the number of cards due for review for this user (learning language, default filter)."""
    user = session.get(User, user_id)
    if not user or not user.lang_learning:
        return 0
    filter_config = FilterConfig(user_id=user_id)
    try:
        resp = generate_lesson_concepts(
            session=session,
            user_id=user_id,
            language=user.lang_learning,
            native_language=user.lang_native,
            max_n=1,
            filter_config=filter_config,
            include_with_user_lemma=True,
            include_without_user_lemma=False,
        )
        return resp.due_cards_count or 0
    except Exception:
        return 0
