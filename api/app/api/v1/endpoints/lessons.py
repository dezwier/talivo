"""
Lesson completion endpoints.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session
from typing import Optional
import logging

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.filter import LessonGenerateRequest
from app.schemas.lesson import (
    CompleteLessonRequest,
    CompleteLessonResponse
)
from app.schemas.lemma import NewCardsResponse
from app.schemas.exercise import (
    Exercise as ExerciseSchema,
    GenerateExercisesRequest,
    GenerateExercisesResponse,
    CalculateClozeBlanksRequest,
    CalculateClozeBlanksResponse,
)
from app.services.srs_service import recompute_user_lemma_srs
from app.services.lesson_generation_service import generate_lesson_concepts
from app.services.lesson_completion_service import complete_lesson_logic
from app.services.exercise_service import generate_exercises, calculate_cloze_blanks

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/lessons", tags=["lessons"])


@router.post("/recompute-srs", status_code=status.HTTP_200_OK)
async def recompute_srs(
    lemma_id: Optional[int] = None,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Recompute UserLemma SRS fields based on Exercise records.
    
    This endpoint recomputes last_review_time, leitner_bin, and next_review_at
    for UserLemma records based on all Exercise records in the database.
    Processes exercises lesson-by-lesson in chronological order.
    
    Args:
        lemma_id: Optional lemma ID. If provided, only recomputes for that lemma.
                  If not provided, recomputes for all user lemmas.
        current_user: The authenticated user
        
    Returns:
        Dict with message and counts of updated records
    """
    user = current_user
    user_id = user.id
    
    # Use user's Leitner configuration
    interval_style = user.leitner_algorithm
    max_bins = user.leitner_max_bins
    interval_start_hours = user.leitner_interval_start
    interval_factor = user.leitner_interval_factor
    
    # Recompute SRS for all exercises (or filtered by lemma_id)
    updated_count = recompute_user_lemma_srs(
        session,
        user_id,
        lemma_id=lemma_id,
        interval_style=interval_style,
        max_bins=max_bins,
        interval_start_hours=interval_start_hours,
        interval_factor=interval_factor
    )
    
    # Commit changes
    try:
        session.commit()
        logger.info(
            f"Recomputed SRS for user {user_id}: {updated_count} user lemmas updated"
        )
    except Exception as e:
        session.rollback()
        logger.error(f"Error recomputing SRS for user {user_id}: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to recompute SRS: {str(e)}"
        )
    
    return {
        "message": f"Successfully recomputed SRS for {updated_count} user lemma(s)",
        "updated_count": updated_count
    }


@router.post("/complete", response_model=CompleteLessonResponse, status_code=status.HTTP_200_OK)
async def complete_lesson(
    request: CompleteLessonRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Complete a lesson by syncing exercises and updating user lemma progress.
    
    This endpoint:
    1. Validates the authenticated user matches the request
    2. Creates a Lesson record with metadata (start/end time, kind, learning language)
    3. Creates Exercise records for all exercises (excluding discovery/summary) linked to the lesson
    4. Gets or creates UserLemma records for each lemma
    5. Updates UserLemma SRS fields based on exercise results
    6. Commits all changes in a transaction
    
    Args:
        request: CompleteLessonRequest with kind, exercises and user_lemmas
        current_user: The authenticated user
        
    Returns:
        CompleteLessonResponse with counts of created/updated records
    """
    try:
        return complete_lesson_logic(
            session=session,
            request=request,
            user=current_user,
        )
    except ValueError as e:
        # Handle validation errors
        error_message = str(e)
        if "not found" in error_message.lower():
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=error_message
            ) from e
        elif "cannot complete" in error_message.lower():
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=error_message
            ) from e
        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=error_message
            ) from e


@router.post("/generate", response_model=NewCardsResponse)
async def generate_lesson(
    request: LessonGenerateRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Generate a lesson by retrieving concepts based on filters and user_lemma inclusion criteria.
    
    Filters concepts using the same parameters as the dictionary endpoint.
    Only returns concepts that have lemmas in both native and learning languages.
    Returns concepts with both learning and native language lemmas coupled together.
    
    Args:
        request: LessonGenerateRequest containing filter_config, language, and other lesson parameters
        current_user: The authenticated user
    
    Returns:
        NewCardsResponse containing concepts with both native and learning language lemmas
    """
    # Use authenticated user's ID (override any user_id in filter_config for security)
    user_id = current_user.id
    # Update filter_config to use authenticated user's ID
    request.filter_config.user_id = user_id
    
    return generate_lesson_concepts(
        session=session,
        user_id=user_id,
        language=request.language,
        native_language=request.native_language,
        max_n=request.max_n,
        filter_config=request.filter_config,
        include_with_user_lemma=request.include_with_user_lemma,
        include_without_user_lemma=request.include_without_user_lemma,
    )


@router.post("/generate-exercises", response_model=GenerateExercisesResponse, status_code=status.HTTP_200_OK)
async def generate_exercises_endpoint(
    request: GenerateExercisesRequest,
):
    """
    Generate exercises from a list of concepts.
    
    This endpoint generates exercises based on the card mode ('new' or 'learned')
    and the provided concepts. Exercises are generated in the order specified by
    the exercise configuration.
    
    Args:
        request: GenerateExercisesRequest containing concepts and card_mode
    
    Returns:
        GenerateExercisesResponse containing list of generated exercises
    """
    # Convert due_concept_ids list to set if provided
    due_concept_ids = None
    if request.due_concept_ids:
        due_concept_ids = set(request.due_concept_ids)
    
    exercises_dicts = generate_exercises(
        concepts=request.concepts,
        card_mode=request.card_mode,
        due_concept_ids=due_concept_ids,
    )
    
    # Convert dicts to Exercise Pydantic models
    exercises = [ExerciseSchema(**exercise_dict) for exercise_dict in exercises_dicts]
    
    return GenerateExercisesResponse(exercises=exercises)


@router.post("/calculate-cloze-blanks", response_model=CalculateClozeBlanksResponse, status_code=status.HTTP_200_OK)
async def calculate_cloze_blanks_endpoint(
    request: CalculateClozeBlanksRequest,
):
    """
    Calculate which word indices to blank in a cloze exercise.
    
    This endpoint takes a phrase and calculates which words should be blanked
    based on either a blank percentage or exact blank count.
    
    Args:
        request: CalculateClozeBlanksRequest containing phrase and blank configuration
    
    Returns:
        CalculateClozeBlanksResponse containing list of word indices to blank (0-based)
    """
    blank_indices = calculate_cloze_blanks(
        phrase=request.phrase,
        blank_percentage=request.blank_percentage,
        blank_count=request.blank_count,
    )
    
    return CalculateClozeBlanksResponse(blank_indices=blank_indices)
