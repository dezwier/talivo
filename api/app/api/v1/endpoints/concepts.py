"""
Concept CRUD endpoints.
"""
import logging
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.exc import IntegrityError
from sqlmodel import Session

from app.core.analytics import analytics
from app.core.config import ADMIN_EFFECTIVE_DAILY_QUOTA
from app.core.database import get_session
from app.core.security import get_current_user, get_current_user_optional
from app.models.models import User
from app.schemas.concept import (
    CardSetupStatusResponse,
    ConceptCountResponse,
    ConceptResponse,
    CreateConceptOnlyRequest,
    CreateConceptOnlyResponse,
    DailyQuotaResponse,
    UpdateConceptRequest,
)
from app.services.ai_model_service import user_model_order
from app.services.card_setup_service import build_setup_status
from app.services.concept_service import (
    NOT_GIVEN,
    create_concept_response,
    create_concept_responses,
    create_concept_with_topics,
    delete_concept_and_associated_resources,
    get_concept_by_id,
    get_concepts_paginated,
    get_daily_concept_creation_count,
    get_daily_concept_limit,
    update_concept_logic,
    user_can_edit_concept,
)
from app.services.concept_service import (
    get_concept_count_with_lemmas_for_languages as count_concepts_with_lemmas_for_languages,
)
from app.services.concept_service import (
    get_concepts_by_term as get_concepts_by_term_service,
)
from app.services.concept_service import (
    get_total_concept_count as get_total_concept_count_service,
)
from app.services.subscription_service import is_user_subscriber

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
    return create_concept_responses(concepts, session)


@router.get("/daily-quota", response_model=DailyQuotaResponse)
def get_daily_quota(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """
    Get daily concept creation quota (today = user's timezone; server time authoritative).
    Limits are configured via platform config (free vs subscriber; admin: unlimited).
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
        session.commit()
        analytics.track(current_user.id, "card_created")
        concept_response = create_concept_response(
            concept, session, topic_ids=request.topic_ids or [],
            image_order=user_model_order(current_user, "image"),
        )
        cards_created_today = created_today
        cards_remaining_today = max(0, limit - created_today)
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
    return create_concept_responses(concepts, session)

@router.get("/{concept_id}/card-setup-status", response_model=CardSetupStatusResponse)
async def get_card_setup_status(
    concept_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Poll post-create setup progress: per-language lemmas and grammar breakdown."""
    if not user_can_edit_concept(session, concept_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Concept does not belong to you",
        )
    status_data = await build_setup_status(session, concept_id)
    if status_data is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No card setup in progress for this concept",
        )
    return CardSetupStatusResponse(**status_data)


@router.get("/{concept_id}", response_model=ConceptResponse)
async def get_concept(
    concept_id: int,
    session: Session = Depends(get_session),
    current_user: Optional[User] = Depends(get_current_user_optional),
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

    return create_concept_response(
        concept, session, image_order=user_model_order(current_user, "image"),
    )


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
        return create_concept_response(
            concept, session, image_order=user_model_order(current_user, "image"),
        )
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

    count = count_concepts_with_lemmas_for_languages(session, language_codes)
    return ConceptCountResponse(count=count)


