"""
Lesson completion endpoints.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session, select
from typing import Dict, Optional
import logging

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User, UserLemma, Lemma, Exercise, Lesson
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
from app.services.srs_service import update_srs_for_lesson, recompute_user_lemma_srs
from app.services.lesson_service import generate_lesson_concepts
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
    # Verify user_id in request matches authenticated user
    if request.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cannot complete lesson for another user"
        )
    
    user = current_user
    
    # Validate that user has a learning language
    if not user.lang_learning:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="User must have a learning language set"
        )
    
    learning_language = user.lang_learning.lower()
    
    # Calculate lesson start_time and end_time from exercises
    # Filter out discovery and summary exercises for timing calculation
    valid_exercises = [
        ex for ex in request.exercises 
        if ex.exercise_type not in ['discovery', 'summary']
    ]
    
    if not valid_exercises:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No valid exercises provided (only discovery/summary exercises)"
        )
    
    lesson_start_time = min(ex.start_time for ex in valid_exercises)
    lesson_end_time = max(ex.end_time for ex in valid_exercises)
    
    # Validate learning language exists in languages table
    from app.models.models import Language
    language = session.exec(
        select(Language).where(Language.code == learning_language)
    ).first()
    if not language:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid learning language code: {learning_language}"
        )
    
    # Create Lesson record
    lesson = Lesson(
        user_id=request.user_id,
        learning_language=learning_language,
        kind=request.kind,
        start_time=lesson_start_time,
        end_time=lesson_end_time
    )
    session.add(lesson)
    session.flush()  # Flush to get the lesson ID
    
    # Get or create UserLemma records for each lemma_id
    user_lemma_map: Dict[int, UserLemma] = {}
    lemma_ids = set()
    
    # Collect all lemma_ids from exercises (backend calculates SRS from exercises, not user_lemmas)
    for exercise in request.exercises:
        lemma_ids.add(exercise.lemma_id)
    
    # Get or create UserLemma for each lemma_id
    for lemma_id in lemma_ids:
        # Verify lemma exists
        lemma = session.get(Lemma, lemma_id)
        if not lemma:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Lemma with id {lemma_id} not found"
            )
        
        # Verify lemma is in user's learning language
        if lemma.language_code.lower() != learning_language:
            logger.warning(
                f"Lemma {lemma_id} language {lemma.language_code} doesn't match "
                f"user {request.user_id} learning language {learning_language}"
            )
            # Continue anyway - the frontend should handle this, but we'll log it
        
        # Get or create UserLemma
        user_lemma = session.exec(
            select(UserLemma).where(
                UserLemma.user_id == request.user_id,
                UserLemma.lemma_id == lemma_id
            )
        ).first()
        
        if not user_lemma:
            # Create new UserLemma
            user_lemma = UserLemma(
                user_id=request.user_id,
                lemma_id=lemma_id,
                leitner_bin=0,
                next_review_at=None
            )
            session.add(user_lemma)
            session.flush()  # Flush to get the ID
        
        user_lemma_map[lemma_id] = user_lemma
    
    # Create Exercise records
    created_exercises_count = 0
    
    for exercise_data in request.exercises:
        # Skip discovery and summary exercises
        if exercise_data.exercise_type in ['discovery', 'summary']:
            continue
        
        user_lemma = user_lemma_map.get(exercise_data.lemma_id)
        if not user_lemma:
            logger.error(f"UserLemma not found for lemma_id {exercise_data.lemma_id}")
            continue
        
        # Create Exercise record with lesson_id
        exercise = Exercise(
            user_lemma_id=user_lemma.id,
            lesson_id=lesson.id,
            exercise_type=exercise_data.exercise_type,
            result=exercise_data.result,
            start_time=exercise_data.start_time,
            end_time=exercise_data.end_time
        )
        session.add(exercise)
        created_exercises_count += 1
    
    # Commit lesson and exercise records together
    try:
        session.commit()
        logger.info(
            f"Created lesson {lesson.id} with {created_exercises_count} exercises for user {request.user_id}"
        )
    except Exception as e:
        session.rollback()
        logger.error(f"Error creating lesson and exercises for user {request.user_id}: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to create lesson and exercises: {str(e)}"
        )
    
    # Update SRS for all affected user lemmas based on exercises in this lesson
    updated_user_lemmas_count = 0
    lemma_ids_to_update = set()
    
    # Collect all lemma_ids that had exercises created
    for exercise_data in request.exercises:
        if exercise_data.exercise_type not in ['discovery', 'summary']:
            lemma_ids_to_update.add(exercise_data.lemma_id)
    
    # Update SRS for each user lemma using lesson-based logic
    # Use user's Leitner configuration
    interval_style = user.leitner_algorithm
    max_bins = user.leitner_max_bins
    interval_start_hours = user.leitner_interval_start
    interval_factor = user.leitner_interval_factor
    
    for lemma_id in lemma_ids_to_update:
        user_lemma = user_lemma_map.get(lemma_id)
        if user_lemma:
            update_srs_for_lesson(
                session=session,
                user_lemma=user_lemma,
                lesson_id=lesson.id,
                interval_style=interval_style,
                max_bins=max_bins,
                interval_start_hours=interval_start_hours,
                interval_factor=interval_factor
            )
            updated_user_lemmas_count += 1
    
    # Commit SRS updates
    try:
        session.commit()
        logger.info(
            f"Lesson completed for user {request.user_id}: "
            f"{created_exercises_count} exercises created, "
            f"{updated_user_lemmas_count} user lemmas updated"
        )
    except Exception as e:
        session.rollback()
        logger.error(f"Error updating SRS for user {request.user_id}: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to update SRS: {str(e)}"
        )
    
    return CompleteLessonResponse(
        message="Lesson completed successfully",
        created_exercises_count=created_exercises_count,
        updated_user_lemmas_count=updated_user_lemmas_count
    )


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
