"""
Lesson completion endpoints.
"""
# pylint: disable=unexpected-keyword-arg
import logging
import random
from datetime import datetime
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session

from app.core.analytics import analytics
from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.exercise import (
    CalculateClozeBlanksRequest,
    CalculateClozeBlanksResponse,
    GenerateExercisesRequest,
    GenerateExercisesResponse,
)
from app.schemas.exercise import (
    Exercise as ExerciseSchema,
)
from app.schemas.filter import LessonGenerateRequest
from app.schemas.lemma import NewCardsResponse
from app.schemas.lesson import CompleteLessonRequest, CompleteLessonResponse
from app.services.course_service.read import lesson_theory_cards
from app.services.course_service.review import TheoryItemNotFound
from app.services.exercise_service.service import calculate_cloze_blanks, generate_exercises
from app.services.lesson_service.completion import complete_lesson_logic
from app.services.lesson_service.generation import generate_lesson_concepts
from app.services.srs_service import recompute_user_lemma_script_srs

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/lessons", tags=["lessons"])


def _clone_filter_for_learning_status(filter_config, learning_status):
    if learning_status is None:
        return filter_config
    return filter_config.model_copy(update={"learning_status": learning_status})


@router.post("/recompute-srs", status_code=status.HTTP_200_OK)
def recompute_srs(
    lemma_id: Optional[int] = None,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Recompute UserLemmaScript SRS fields based on Exercise records.

    This endpoint recomputes last_review_time, leitner_bin, and next_review_at
    for UserLemmaScript records based on all Exercise records in the database.
    Processes exercises lesson-by-lesson in chronological order.

    Args:
        lemma_id: Optional lemma ID. If provided, only recomputes for that lemma.
                  If not provided, recomputes for all user lemma-script rows.
        current_user: The authenticated user

    Returns:
        Dict with message and counts of updated records
    """
    user_id = current_user.id

    # Recompute SRS for all exercises (or filtered by lemma_id)
    updated_count = recompute_user_lemma_script_srs(
        session,
        user_id,
        lemma_id=lemma_id,
    )

    # Commit changes
    try:
        session.commit()
        logger.info(
            f"Recomputed script-level SRS for user {user_id}: {updated_count} user lemma-script rows updated"
        )
    except Exception as e:
        session.rollback()
        logger.error(f"Error recomputing SRS for user {user_id}: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to recompute SRS"
        )

    return {
        "message": f"Successfully recomputed SRS for {updated_count} user lemma-script row(s)",
        "updated_count": updated_count
    }


@router.post("/complete", response_model=CompleteLessonResponse, status_code=status.HTTP_200_OK)
def complete_lesson(
    request: CompleteLessonRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Complete a lesson by syncing exercises and updating user lemma-script progress.

    This endpoint:
    1. Validates the authenticated user matches the request
    2. Creates a Lesson record with metadata (start/end time, kind, learning language)
    3. Creates Exercise records for all exercises (excluding discovery/summary) linked to the lesson
    4. Gets or creates UserLemmaScript records for each lesson unit (lemma+script)
    5. Updates UserLemmaScript SRS fields based on exercise results
    6. Commits all changes in a transaction

    Args:
        request: CompleteLessonRequest with kind and exercises
        current_user: The authenticated user

    Returns:
        CompleteLessonResponse with counts of created/updated records
    """
    try:
        result = complete_lesson_logic(
            session=session,
            request=request,
            user=current_user,
        )
        analytics.track(current_user.id, "lesson_done", {"kind": request.kind})
        return result
    except TheoryItemNotFound as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e)) from e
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
def generate_lesson(
    request: LessonGenerateRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session)
):
    """
    Generate a lesson by retrieving concepts based on filters and user progress inclusion criteria.

    Filters concepts using the same parameters as the dictionary endpoint.
    Only returns concepts that have lemmas in both native and learning languages.
    Returns concepts with both learning and native language lemmas coupled together.

    card_mode must be one of: "learned" (due review), "new", or "practice".
    """
    user_id = current_user.id
    request.filter_config.user_id = user_id
    card_mode = getattr(request, "card_mode", None)
    response = _generate_concepts(session, request, card_mode, user_id)
    if request.include_theory and card_mode in ("learned", "practice"):
        response.theory_cards = lesson_theory_cards(
            session,
            user_id=user_id,
            native=(request.native_language or current_user.lang_native).lower(),
            learning=request.language.lower(),
            mode=card_mode,
            limit=max(1, (request.max_n or 10) // 7),
            now=datetime.utcnow(),
            rng=random.Random(),
        )
    return response


def _generate_concepts(session: Session, request: LessonGenerateRequest, card_mode, user_id: int):

    if card_mode == "learned":
        return generate_lesson_concepts(
            session=session,
            user_id=user_id,
            language=request.language,
            native_language=request.native_language,
            max_n=request.max_n,
            filter_config=request.filter_config,
            include_with_user_lemma=True,
            include_without_user_lemma=False,
            concept_id=request.concept_id,
            learning_script_codes=request.learning_script_codes,
        )
    if card_mode == "practice":
        return generate_lesson_concepts(
            session=session,
            user_id=user_id,
            language=request.language,
            native_language=request.native_language,
            max_n=request.max_n,
            filter_config=_clone_filter_for_learning_status(
                request.filter_config, "practiced"
            ),
            include_with_user_lemma=True,
            include_without_user_lemma=False,
            concept_id=request.concept_id,
            learning_script_codes=request.learning_script_codes,
        )
    if card_mode == "new":
        max_n = request.max_n if request.max_n is not None else 4
        return generate_lesson_concepts(
            session=session,
            user_id=user_id,
            language=request.language,
            native_language=request.native_language,
            max_n=max_n,
            filter_config=request.filter_config,
            include_with_user_lemma=False,
            include_without_user_lemma=True,
            concept_id=request.concept_id,
            learning_script_codes=request.learning_script_codes,
        )
    return generate_lesson_concepts(
        session=session,
        user_id=user_id,
        language=request.language,
        native_language=request.native_language,
        max_n=request.max_n,
        filter_config=request.filter_config,
        include_with_user_lemma=request.include_with_user_lemma,
        include_without_user_lemma=request.include_without_user_lemma,
        concept_id=request.concept_id,
        learning_script_codes=request.learning_script_codes,
    )


@router.post("/generate-exercises", response_model=GenerateExercisesResponse, status_code=status.HTTP_200_OK)
def generate_exercises_endpoint(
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
        lesson_flow=request.lesson_flow,
    )

    # Convert dicts to Exercise Pydantic models
    exercises = [ExerciseSchema(**exercise_dict) for exercise_dict in exercises_dicts]

    return GenerateExercisesResponse(exercises=exercises)


@router.post("/calculate-cloze-blanks", response_model=CalculateClozeBlanksResponse, status_code=status.HTTP_200_OK)
def calculate_cloze_blanks_endpoint(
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
