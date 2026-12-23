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
    Exercise as ExerciseSchema,
)
from app.schemas.exercise import (
    GenerateExercisesRequest,
    GenerateExercisesResponse,
)
from app.schemas.filter import LessonGenerateRequest
from app.schemas.lemma import NewCardsResponse
from app.schemas.lesson import (
    CompleteLessonRequest,
    CompleteLessonResponse,
    PackPreviewCard,
    PackPreviewResponse,
    PackStatusResponse,
)
from app.services.course_service.read import lesson_theory_cards
from app.services.exercise_service.service import generate_exercises
from app.services.lesson_service.completion import complete_lesson_logic
from app.services.lesson_service.generation import generate_lesson_concepts
from app.services.pack_access import free_pack_progress
from app.services.pack_preview import pack_preview

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/lessons", tags=["lessons"])


def _clone_filter_for_learning_status(filter_config, learning_status):
    if learning_status is None:
        return filter_config
    return filter_config.model_copy(update={"learning_status": learning_status})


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


@router.get("/pack-status", response_model=PackStatusResponse)
def get_pack_status(
    native_language: str,
    learning_language: str,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """How far a free user is in the free pack, and the premium pack after it; empty for Premium."""
    progress = free_pack_progress(
        session, current_user, native=native_language.lower(), learning=learning_language.lower()
    )
    if progress is None:
        return PackStatusResponse()
    return PackStatusResponse(
        pack=progress.pack,
        started_count=progress.started,
        card_count=progress.total,
        finished_pack=progress.pack if progress.finished else None,
        next_pack=progress.next,
    )


@router.get("/pack-preview", response_model=PackPreviewResponse)
def get_pack_preview(
    native_language: str,
    learning_language: str,
    pack: Optional[str] = None,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """A few cards of ``pack`` (``A1.2``), or of the first premium pack: the pictures on the Premium screen."""
    code, cards = pack_preview(
        session, native=native_language.lower(), learning=learning_language.lower(), code=pack
    )
    return PackPreviewResponse(pack=code, cards=[PackPreviewCard(**card._asdict()) for card in cards])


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
