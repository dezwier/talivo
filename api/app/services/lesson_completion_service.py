"""
Lesson completion service for completing lessons and updating SRS.
"""
from sqlmodel import Session, select
from typing import Dict
from datetime import datetime
import logging
from sqlalchemy.exc import IntegrityError

from app.models.models import User, Lemma, LemmaScript, UserLemmaScript, Exercise, Lesson
from app.schemas.lesson import CompleteLessonRequest, CompleteLessonResponse
from app.services.srs_service import update_srs_for_lesson_script

logger = logging.getLogger(__name__)


def complete_lesson_logic(
    session: Session,
    request: CompleteLessonRequest,
    user: User,
) -> CompleteLessonResponse:
    """
    Complete a lesson by syncing exercises and updating user lemma-script progress.
    
    This function:
    1. Validates the user and learning language
    2. Creates a Lesson record with metadata (start/end time, kind, learning language)
    3. Creates Exercise records for all exercises (excluding discovery/summary) linked to the lesson
    4. Gets or creates UserLemmaScript records for each lesson unit (lemma+script)
    5. Updates UserLemmaScript SRS fields based on exercise results
    6. Commits all changes in transactions
    
    Args:
        session: Database session
        request: CompleteLessonRequest with kind and exercises
        user: The authenticated user object
        
    Returns:
        CompleteLessonResponse with counts of created/updated records
        
    Raises:
        ValueError: For validation errors (user mismatch, missing learning language, invalid exercises, etc.)
    """
    # Verify user_id in request matches authenticated user
    if request.user_id != user.id:
        raise ValueError("Cannot complete lesson for another user")
    
    # Validate that user has a learning language
    if not user.lang_learning:
        raise ValueError("User must have a learning language set")
    
    learning_language = user.lang_learning.lower()
    
    # Calculate lesson start_time and end_time from exercises
    # Filter out discovery and summary exercises for timing calculation
    valid_exercises = [
        ex for ex in request.exercises 
        if ex.exercise_type not in ['discovery', 'summary']
    ]
    
    if not valid_exercises:
        raise ValueError("No valid exercises provided (only discovery/summary exercises)")
    
    lesson_start_time = min(ex.start_time for ex in valid_exercises)
    lesson_end_time = max(ex.end_time for ex in valid_exercises)
    
    # Validate learning language exists in languages table
    from app.models.models import Language
    language = session.exec(
        select(Language).where(Language.code == learning_language)
    ).first()
    if not language:
        raise ValueError(f"Invalid learning language code: {learning_language}")
    
    # Create Lesson record
    lesson = Lesson(
        user_id=request.user_id,
        learning_language=learning_language,
        kind=request.kind,
        start_time=lesson_start_time,
        end_time=lesson_end_time
    )
    session.add(lesson)
    try:
        session.flush()  # Flush to get the lesson ID
    except IntegrityError as e:
        session.rollback()
        logger.error(
            "Lesson creation failed for user %s with kind=%s: %s",
            request.user_id,
            request.kind,
            str(e),
        )
        raise ValueError(
            f"Invalid lesson kind '{request.kind}' for current database constraints"
        ) from e
    
    # Get or create UserLemmaScript records for each (lemma_id, script_id)
    user_lemma_script_map: Dict[tuple[int, int], UserLemmaScript] = {}
    lesson_units = set()
    
    # Collect all learning units from exercises (backend calculates SRS from exercises)
    for exercise in request.exercises:
        lesson_units.add((exercise.lemma_id, exercise.script_id))
    
    # Get or create UserLemmaScript for each lesson unit
    for lemma_id, script_id in lesson_units:
        # Verify lemma exists
        lemma = session.get(Lemma, lemma_id)
        if not lemma:
            raise ValueError(f"Lemma with id {lemma_id} not found")

        lemma_script = session.exec(
            select(LemmaScript).where(
                LemmaScript.lemma_id == lemma_id,
                LemmaScript.script_id == script_id,
            )
        ).first()
        if lemma_script is None:
            raise ValueError(
                f"LemmaScript not found for lemma_id={lemma_id}, script_id={script_id}"
            )
        
        # Verify lemma is in user's learning language
        if lemma.language_code.lower() != learning_language:
            logger.warning(
                f"Lemma {lemma_id} language {lemma.language_code} doesn't match "
                f"user {request.user_id} learning language {learning_language}"
            )
            # Continue anyway - the frontend should handle this, but we'll log it
        
        # Get or create UserLemmaScript
        user_lemma_script = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == request.user_id,
                UserLemmaScript.lemma_id == lemma_id,
                UserLemmaScript.script_id == script_id,
            )
        ).first()

        if not user_lemma_script:
            user_lemma_script = UserLemmaScript(
                user_id=request.user_id,
                lemma_id=lemma_id,
                script_id=script_id,
                leitner_bin=0,
                next_review_at=None,
            )
            session.add(user_lemma_script)
            session.flush()  # Flush to get the ID

        user_lemma_script_map[(lemma_id, script_id)] = user_lemma_script
    
    # Create Exercise records
    created_exercises_count = 0
    
    for exercise_data in request.exercises:
        # Skip discovery and summary exercises
        if exercise_data.exercise_type in ['discovery', 'summary']:
            continue
        
        user_lemma_script = user_lemma_script_map.get(
            (exercise_data.lemma_id, exercise_data.script_id)
        )
        if not user_lemma_script:
            logger.error(
                "UserLemmaScript not found for lemma_id=%s script_id=%s",
                exercise_data.lemma_id,
                exercise_data.script_id,
            )
            continue
        
        # Create Exercise record with lesson_id
        exercise = Exercise(
            user_lemma_script_id=user_lemma_script.id,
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
        raise ValueError(f"Failed to create lesson and exercises: {str(e)}")
    
    # Update SRS for all affected user lemma-script rows based on exercises in this lesson
    updated_user_lemmas_count = 0
    units_to_update = set()
    
    # Collect all lemma_ids that had exercises created
    for exercise_data in request.exercises:
        if exercise_data.exercise_type not in ['discovery', 'summary']:
            units_to_update.add((exercise_data.lemma_id, exercise_data.script_id))
    
    # Update SRS for each user lemma-script row using lesson-based logic (Fibonacci only, no bin cap)
    interval_start_hours = user.leitner_interval_start
    completion_time = datetime.utcnow()
    
    for unit_key in units_to_update:
        user_lemma_script = user_lemma_script_map.get(unit_key)
        if user_lemma_script:
            if request.kind == "practice":
                # Dedicated practice mode never mutates SRS.
                continue
            if (
                request.kind == "learned"
                and user_lemma_script.next_review_at is not None
                and user_lemma_script.next_review_at > completion_time
            ):
                # Practice cards (not yet due) should not advance or regress SRS bins/times.
                continue
            update_srs_for_lesson_script(
                session=session,
                user_lemma_script=user_lemma_script,
                lesson_id=lesson.id,
                interval_start_hours=interval_start_hours,
            )
            updated_user_lemmas_count += 1
    
    # Commit SRS updates
    try:
        session.commit()
        logger.info(
            f"Lesson completed for user {request.user_id}: "
            f"{created_exercises_count} exercises created, "
            f"{updated_user_lemmas_count} user lemma-script rows updated"
        )
    except Exception as e:
        session.rollback()
        logger.error(f"Error updating SRS for user {request.user_id}: {str(e)}")
        raise ValueError(f"Failed to update SRS: {str(e)}")

    if request.kind in ("learned", "new"):
        from app.services.cards_due_notification_service import sync_user_due_cards_state

        try:
            sync_user_due_cards_state(session, user)
            session.commit()
        except Exception as e:
            session.rollback()
            logger.warning(
                "Failed to sync cards-due notification state for user %s: %s",
                request.user_id,
                e,
            )

    return CompleteLessonResponse(
        message="Lesson completed successfully",
        created_exercises_count=created_exercises_count,
        updated_user_lemmas_count=updated_user_lemmas_count
    )
