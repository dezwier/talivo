"""
Concept CRUD endpoints.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session
from sqlalchemy.exc import IntegrityError
import logging
from app.core.database import get_session
from app.core.security import get_current_user, get_current_user_optional
from app.models.models import Concept, Lemma, User
from app.schemas.concept import (
    ConceptResponse, ConceptCountResponse, CreateConceptOnlyRequest,
    CreateConceptOnlyResponse, DailyQuotaResponse,
    GetConceptsWithMissingLanguagesRequest, ConceptsWithMissingLanguagesResponse,
    ConceptWithMissingLanguages, UpdateConceptRequest
)
from app.services.filter_service import (
    parse_topic_ids,
    build_base_filtered_query,
)
from app.core.config import settings, ADMIN_EFFECTIVE_DAILY_QUOTA
from app.services.subscription_service import is_user_subscriber
from app.services.lemma_script_service import get_default_script_texts_for_lemmas
from app.services.concept_service import (
    delete_concept_and_associated_resources,
    create_concept_with_topics,
    update_concept_logic,
    user_can_edit_concept,
    get_concepts_paginated,
    get_concept_by_id,
    get_concepts_by_term as get_concepts_by_term_service,
    get_total_concept_count as get_total_concept_count_service,
    get_concept_count_with_lemmas_for_languages,
    get_concepts_with_missing_languages_data,
    create_concept_response,
    get_daily_concept_creation_count,
    get_daily_concept_limit,
    log_concept_creation_for_quota,
    NOT_GIVEN,
)
from typing import List, Optional

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/concepts", tags=["concepts"])


@router.get("", response_model=List[ConceptResponse])
async def get_concepts(
    skip: int = 0,
    limit: int = 100,
    session: Session = Depends(get_session)
):
    """
    Get all concepts with pagination.
    
    Args:
        skip: Number of concepts to skip
        limit: Maximum number of concepts to return
    
    Returns:
        List of concepts
    """
    concepts = get_concepts_paginated(session, skip=skip, limit=limit)
    return [create_concept_response(concept, session) for concept in concepts]


@router.get("/daily-quota", response_model=DailyQuotaResponse)
async def get_daily_quota(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    f"""
    Get daily concept creation quota (today = user's timezone; server time authoritative).
    Free: {settings.daily_limit_free}/day, Subscriber: {settings.daily_limit_subscriber}/day.
    """
    created_today = get_daily_concept_creation_count(
        session, current_user.id, timezone_str=current_user.timezone
    )
    if getattr(current_user, "is_admin", False):
        limit = ADMIN_EFFECTIVE_DAILY_QUOTA
    else:
        limit = get_daily_concept_limit(is_user_subscriber(session, current_user.id))
    return DailyQuotaResponse(
        created_today=created_today,
        limit=limit,
        remaining_today=max(0, limit - created_today),
    )


@router.post("/generate-only", response_model=CreateConceptOnlyResponse, status_code=status.HTTP_201_CREATED)
async def create_concept_only(
    request: CreateConceptOnlyRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Create a concept without generating lemmas.
    Enforces daily limit (from app.core.config settings). "Today" = user's timezone (server time).

    Returns created concept plus cards_created_today and cards_remaining_today.
    """
    is_admin = getattr(current_user, "is_admin", False)
    created_today = get_daily_concept_creation_count(
        session, current_user.id, timezone_str=current_user.timezone
    )
    limit = (
        ADMIN_EFFECTIVE_DAILY_QUOTA
        if is_admin
        else get_daily_concept_limit(is_user_subscriber(session, current_user.id))
    )
    if not is_admin and created_today >= limit:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"Daily limit reached ({limit} cards per day). Resets at midnight in your timezone.",
        )
    try:
        concept = create_concept_with_topics(
            session=session,
            term=request.term,
            user_id=current_user.id,
            description=request.description,
            attribution=request.attribution,
            topic_ids=request.topic_ids,
            photo_created_at=request.photo_created_at,
        )
        if not is_admin:
            log_concept_creation_for_quota(session, current_user.id)
        session.commit()
        concept_response = create_concept_response(concept, session, topic_ids=request.topic_ids or [])
        cards_created_today = created_today + 1
        cards_remaining_today = max(0, limit - cards_created_today)
        return CreateConceptOnlyResponse(
            concept=concept_response,
            cards_created_today=cards_created_today,
            cards_remaining_today=cards_remaining_today,
        )
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(e)
        ) from e
    except IntegrityError as e:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Failed to create concept: constraint violation"
        ) from e


@router.get("/by-term", response_model=List[ConceptResponse])
async def get_concepts_by_term(
    term: str,
    session: Session = Depends(get_session)
):
    """
    Get all concepts that match the given term.
    
    Searches for concepts where the term field matches (case-insensitive).
    Uses partial matching - will find concepts where the term contains the search term.
    
    Args:
        term: The term to search for
    
    Returns:
        List of concepts matching the term
    """
    if not term or not term.strip():
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Term parameter cannot be empty"
        )
    
    concepts = get_concepts_by_term_service(session, term)
    return [create_concept_response(concept, session) for concept in concepts]

@router.get("/{concept_id}", response_model=ConceptResponse)
async def get_concept(
    concept_id: int,
    session: Session = Depends(get_session)
):
    """
    Get a concept by ID.
    
    Args:
        concept_id: The concept ID
    
    Returns:
        The concept
    """
    concept = get_concept_by_id(session, concept_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Concept not found"
        )
    
    return create_concept_response(concept, session)


@router.put("/{concept_id}", response_model=ConceptResponse)
async def update_concept(
    concept_id: int,
    request: UpdateConceptRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Update a concept.
    Quota is not consumed here. Edit of card consumes 1 quota when batch generation runs (lemma endpoints).
    
    Args:
        concept_id: The concept ID
        request: Update request with fields to update
        current_user: The authenticated user
    
    Returns:
        The updated concept
    """
    try:
        # Use exclude_unset so we can distinguish "omit" from "set to null" for optional fields
        body = request.model_dump(exclude_unset=True)
        concept = update_concept_logic(
            session=session,
            concept_id=concept_id,
            user_id=current_user.id,
            term=body.get('term'),
            description=body.get('description'),
            attribution=body.get('attribution'),
            topic_ids=body.get('topic_ids'),
            photo_created_at=body['photo_created_at'] if 'photo_created_at' in body else NOT_GIVEN,
        )
        return create_concept_response(concept, session, topic_ids=request.topic_ids)
    except ValueError as e:
        # Handle validation errors
        error_message = str(e)
        if "not found" in error_message.lower():
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=error_message
            ) from e
        elif "cannot update" in error_message.lower() or "cannot assign" in error_message.lower():
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=error_message
            ) from e
        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=error_message
            ) from e
    except IntegrityError as e:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Failed to update concept: constraint violation"
        ) from e


@router.delete("/{concept_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_concept(
    concept_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Delete a concept and all its associated lemmas, user progress rows, and image files.
    This will delete:
    - All UserLemmaScript rows that reference lemmas for this concept
    - All Lemmas for this concept
    - The concept's image file (if it exists)
    - The Concept itself
    """
    # Verify concept exists and user can delete it (owner or has edit access via shared topic)
    concept = get_concept_by_id(session, concept_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Concept not found"
        )
    
    if not user_can_edit_concept(session, concept_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cannot delete another user's concept"
        )
    
    try:
        delete_concept_and_associated_resources(session, concept_id)
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(e)
        )
    
    return None


@router.get("/count/total", response_model=ConceptCountResponse)
async def get_total_concept_count(
    current_user: Optional[User] = Depends(get_current_user_optional),
    session: Session = Depends(get_session)
):
    """
    Get the total count of concepts the user has access to (same as dictionary).
    Counts concepts where user is owner, or from topics where user is shared/subscribed.
    When not authenticated, returns 0.
    """
    user_id = current_user.id if current_user else None
    count = get_total_concept_count_service(session, user_id=user_id)
    return ConceptCountResponse(count=count)


@router.get("/count/with-lemmas-for-languages", response_model=ConceptCountResponse)
async def get_concept_count_with_lemmas_for_languages(
    languages: str,
    session: Session = Depends(get_session)
):
    """
    Get the count of concepts that have lemmas with terms for all of the given languages.
    
    Args:
        languages: Comma-separated list of language codes (e.g., "en,fr,es")
    
    Returns:
        Count of concepts that have lemmas with terms for all specified languages
    """
    if not languages or not languages.strip():
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="languages parameter is required and cannot be empty"
        )
    
    # Parse language codes
    language_codes = [lang.strip().lower() for lang in languages.split(',') if lang.strip()]
    
    if not language_codes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one valid language code must be provided"
        )
    
    count = get_concept_count_with_lemmas_for_languages(session, language_codes)
    return ConceptCountResponse(count=count)


@router.post("/missing-languages", response_model=ConceptsWithMissingLanguagesResponse)
async def get_concepts_with_missing_languages(
    request: GetConceptsWithMissingLanguagesRequest,
    session: Session = Depends(get_session)
):
    """
    Get concepts that are missing lemmas or have incomplete lemmas (missing term/ipa/description) 
    for the specified languages.
    
    This endpoint returns concepts that don't have complete lemmas for one or more of the
    specified languages. It uses the exact same filters as the dictionary endpoint.
    It's useful for identifying concepts that need lemma generation for specific languages.
    
    Args:
        request: GetConceptsWithMissingLanguagesRequest with languages and filters
    
    Returns:
        ConceptsWithMissingLanguagesResponse with list of concepts and their missing languages
    """
    # Validate languages
    if not request.languages or len(request.languages) == 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one language must be specified"
        )
    
    # Validate all language codes exist
    from app.services.lemma_service import validate_language_codes
    language_codes = [lang.lower() for lang in request.languages]
    validate_language_codes(session, language_codes)
    
    # Parse filters using the same helper functions as dictionary endpoint
    topic_id_list = parse_topic_ids(','.join(map(str, request.topic_ids)) if request.topic_ids else None)

    # Build base filtered query using the exact same function as dictionary endpoint
    concept_query = build_base_filtered_query(
        user_id=request.user_id,
        topic_id_list=topic_id_list,
        include_without_topic=request.include_without_topic,
        has_images=request.has_images,
        has_audio=None,
        is_complete=request.is_complete,
        visible_language_codes=language_codes,
        search=request.search,
    )
    
    # Get all concepts and lemmas using service function
    all_concepts, concept_lemmas_map = get_concepts_with_missing_languages_data(
        session, concept_query, language_codes
    )
    
    # Find concepts with missing or incomplete lemmas
    all_lemmas = [
        lemma
        for language_map in concept_lemmas_map.values()
        for lemma in language_map.values()
        if lemma is not None and lemma.id is not None
    ]
    default_text_by_lemma_id = get_default_script_texts_for_lemmas(
        session,
        [lemma.id for lemma in all_lemmas if lemma.id is not None],
    )
    result_concepts = []
    for concept in all_concepts:
        # Get lemmas for this concept (if any)
        concept_lemmas = concept_lemmas_map.get(concept.id, {})
        
        # Find which languages are missing or have incomplete data
        missing_languages = []
        for lang_code in language_codes:
            lemma = concept_lemmas.get(lang_code)
            
            if lemma is None:
                # Lemma doesn't exist at all
                missing_languages.append(lang_code)
            else:
                # Helper function to check if a field is missing (None, empty, or whitespace only)
                def is_missing(field_value):
                    return field_value is None or (isinstance(field_value, str) and not field_value.strip())
                
                # Check if lemma is missing term, ipa, or description
                has_missing_data = (
                    is_missing(default_text_by_lemma_id.get(lemma.id, "") if lemma.id is not None else "") or
                    is_missing(lemma.ipa) or
                    is_missing(lemma.description)
                )
                if has_missing_data:
                    missing_languages.append(lang_code)
        
        # Only include concepts that are missing at least one language or have incomplete lemmas
        if missing_languages:
            concept_response = create_concept_response(concept, session)
            
            result_concepts.append(ConceptWithMissingLanguages(
                concept=concept_response,
                missing_languages=missing_languages
            ))
    
    return ConceptsWithMissingLanguagesResponse(concepts=result_concepts)
