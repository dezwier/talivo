"""
Lesson completion endpoints.
"""
# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false
# pylint: disable=unexpected-keyword-arg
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
from app.services.srs_service import recompute_user_lemma_script_srs
from app.services.lesson_generation_service import generate_lesson_concepts
from app.services.lesson_completion_service import complete_lesson_logic
from app.services.exercise_service import generate_exercises, calculate_cloze_blanks
from app.services.learning_status_service import parse_selected_learning_statuses

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/lessons", tags=["lessons"])

LESSON_SCENARIOS = {
    "review_cards": {
        "card_mode": "learned",
        "include_with_user_lemma": True,
        "include_without_user_lemma": False,
        "learning_status": "due",
        "max_n_strategy": "request",
        "effective_card_mode": "learned",
    },
    "new_cards": {
        "card_mode": "new",
        "include_with_user_lemma": False,
        "include_without_user_lemma": True,
        "learning_status": None,
        "max_n_strategy": "new_default",
        "effective_card_mode": "new",
    },
    "practice_cards": {
        "card_mode": "learned",
        "include_with_user_lemma": True,
        "include_without_user_lemma": False,
        "learning_status": "practiced,graduated",
        "max_n_strategy": "request",
        "effective_card_mode": "learned",
    },
}


def _clone_filter_for_learning_status(filter_config, learning_status):
    if learning_status is None:
        return filter_config
    return filter_config.model_copy(update={"learning_status": learning_status})


def _scenario_max_n(request: LessonGenerateRequest, scenario_key: str):
    strategy = LESSON_SCENARIOS[scenario_key]["max_n_strategy"]
    if strategy == "new_default":
        return request.max_n if request.max_n is not None else 4
    return request.max_n


def _auto_mode_try_flags(filter_config):
    """
    Decide which auto-mode scenarios match the user's learning_status filter.

    When the filter excludes a category (e.g. only \"new\"), we must not run
    earlier scenarios that inject a different learning_status (review forces
    \"due\"), otherwise due cards appear despite the filter.
    """
    selected = parse_selected_learning_statuses(
        getattr(filter_config, "learning_status", None)
    )
    if selected is None:
        return True, True, True
    try_review = "due" in selected
    try_new = "new" in selected
    try_practice = bool({"practiced", "graduated"} & selected)
    return try_review, try_new, try_practice


def _build_new_cards_response(source: NewCardsResponse, effective_card_mode: str) -> NewCardsResponse:
    return NewCardsResponse(
        concepts=source.concepts,
        native_language=source.native_language,
        total_concepts_count=source.total_concepts_count,
        filtered_concepts_count=source.filtered_concepts_count,
        concepts_with_both_languages_count=source.concepts_with_both_languages_count,
        concepts_without_cards_count=source.concepts_without_cards_count,
        due_concept_ids=source.due_concept_ids,
        due_cards_count=source.due_cards_count,
        effective_card_mode=effective_card_mode,
    )


@router.post("/recompute-srs", status_code=status.HTTP_200_OK)
async def recompute_srs(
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
    user = current_user
    user_id = user.id
    
    # Use user's Leitner configuration (Fibonacci only, no bin cap)
    interval_start_hours = user.leitner_interval_start
    
    # Recompute SRS for all exercises (or filtered by lemma_id)
    updated_count = recompute_user_lemma_script_srs(
        session,
        user_id,
        lemma_id=lemma_id,
        interval_start_hours=interval_start_hours,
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
            detail=f"Failed to recompute SRS: {str(e)}"
        )
    
    return {
        "message": f"Successfully recomputed SRS for {updated_count} user lemma-script row(s)",
        "updated_count": updated_count
    }


@router.post("/complete", response_model=CompleteLessonResponse, status_code=status.HTTP_200_OK)
async def complete_lesson(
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
    Generate a lesson by retrieving concepts based on filters and user progress inclusion criteria.
    
    Filters concepts using the same parameters as the dictionary endpoint.
    Only returns concepts that have lemmas in both native and learning languages.
    Returns concepts with both learning and native language lemmas coupled together.
    
    When card_mode is "auto", tries due/learned cards first (one round-trip); if none, returns new cards.
    """
    user_id = current_user.id
    request.filter_config.user_id = user_id
    card_mode = getattr(request, "card_mode", None)

    if card_mode == "auto":
        try_review, try_new, try_practice = _auto_mode_try_flags(request.filter_config)

        if try_review:
            review_cfg = LESSON_SCENARIOS["review_cards"]
            review_resp = generate_lesson_concepts(
                session=session,
                user_id=user_id,
                language=request.language,
                native_language=request.native_language,
                max_n=_scenario_max_n(request, "review_cards"),
                filter_config=_clone_filter_for_learning_status(
                    request.filter_config, review_cfg["learning_status"]
                ),
                include_with_user_lemma=review_cfg["include_with_user_lemma"],
                include_without_user_lemma=review_cfg["include_without_user_lemma"],
                concept_id=request.concept_id,
                learning_script_codes=request.learning_script_codes,
            )
            if review_resp.concepts:
                return _build_new_cards_response(
                    review_resp,
                    review_cfg["effective_card_mode"],
                )

        if try_new:
            new_cfg = LESSON_SCENARIOS["new_cards"]
            new_resp = generate_lesson_concepts(
                session=session,
                user_id=user_id,
                language=request.language,
                native_language=request.native_language,
                max_n=_scenario_max_n(request, "new_cards"),
                filter_config=_clone_filter_for_learning_status(
                    request.filter_config, new_cfg["learning_status"]
                ),
                include_with_user_lemma=new_cfg["include_with_user_lemma"],
                include_without_user_lemma=new_cfg["include_without_user_lemma"],
                concept_id=request.concept_id,
                learning_script_codes=request.learning_script_codes,
            )
            if new_resp.concepts:
                return _build_new_cards_response(
                    new_resp,
                    new_cfg["effective_card_mode"],
                )

        if try_practice:
            practice_cfg = LESSON_SCENARIOS["practice_cards"]
            practice_resp = generate_lesson_concepts(
                session=session,
                user_id=user_id,
                language=request.language,
                native_language=request.native_language,
                max_n=_scenario_max_n(request, "practice_cards"),
                filter_config=_clone_filter_for_learning_status(
                    request.filter_config, practice_cfg["learning_status"]
                ),
                include_with_user_lemma=practice_cfg["include_with_user_lemma"],
                include_without_user_lemma=practice_cfg["include_without_user_lemma"],
                concept_id=request.concept_id,
                learning_script_codes=request.learning_script_codes,
            )
            return _build_new_cards_response(
                practice_resp,
                practice_cfg["effective_card_mode"],
            )

        user = session.get(User, user_id)
        native = (
            request.native_language
            or (user.lang_native if user else None)
            or "en"
        )
        return NewCardsResponse(
            concepts=[],
            native_language=native,
            total_concepts_count=0,
            filtered_concepts_count=0,
            concepts_with_both_languages_count=0,
            concepts_without_cards_count=0,
            due_concept_ids=None,
            due_cards_count=0,
            effective_card_mode=None,
        )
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
        practice_cfg = LESSON_SCENARIOS["practice_cards"]
        return generate_lesson_concepts(
            session=session,
            user_id=user_id,
            language=request.language,
            native_language=request.native_language,
            max_n=request.max_n,
            filter_config=_clone_filter_for_learning_status(
                request.filter_config, practice_cfg["learning_status"]
            ),
            include_with_user_lemma=practice_cfg["include_with_user_lemma"],
            include_without_user_lemma=practice_cfg["include_without_user_lemma"],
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
        lesson_flow=request.lesson_flow,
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
