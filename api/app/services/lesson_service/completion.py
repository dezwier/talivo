"""
Lesson completion service for completing lessons and updating SRS.
"""
import logging
from datetime import datetime
from typing import Dict, Optional

from sqlalchemy.exc import IntegrityError, InterfaceError, OperationalError
from sqlmodel import Session, select

from app.models.models import (
    Exercise,
    Lemma,
    LemmaScript,
    Lesson,
    TheoryCard,
    User,
    UserLemmaScript,
)
from app.schemas.lesson import CompleteLessonRequest, CompleteLessonResponse
from app.services.course_service.review import (
    record_theory_exercises,
    valid_theory_items,
)
from app.services.srs_service import update_srs_for_lesson_script
from app.services.symbol_service.review import (
    record_symbol_exercises,
    symbol_learning_language,
    valid_symbol_items,
)
from app.services.user_service.streaks import record_lesson_answers

logger = logging.getLogger(__name__)


def _recorded_lesson_response(
    session: Session, user_id: int, client_id: str
) -> Optional[CompleteLessonResponse]:
    """The answer for a lesson that is already recorded under ``client_id``, else None."""
    lesson = session.exec(
        select(Lesson).where(Lesson.user_id == user_id, Lesson.client_id == client_id)
    ).first()
    if lesson is None:
        return None
    rows = session.exec(
        select(
            Exercise.user_lemma_script_id, Exercise.user_theory_card_id, Exercise.user_symbol_card_id
        ).where(Exercise.lesson_id == lesson.id)
    ).all()
    word_rows = [row[0] for row in rows if row[0] is not None]
    return CompleteLessonResponse(
        message="Lesson already recorded",
        created_exercises_count=len(word_rows),
        updated_user_lemmas_count=len(set(word_rows)),
        updated_theory_cards_count=(
            0 if lesson.kind == "practice"
            else len({row[1] for row in rows if row[1] is not None})
        ),
        updated_symbol_cards_count=(
            0 if lesson.kind == "practice"
            else len({row[2] for row in rows if row[2] is not None})
        ),
    )


def _theory_learning_languages(session: Session, request: CompleteLessonRequest) -> set[str]:
    """The learning language of the first theory card of the lesson that exists (none: empty)."""
    for item in request.theory_exercises:
        card = session.get(TheoryCard, item.theory_card_id)
        if card is not None:
            return {card.learning_language_code.lower()}
    return set()


def _leaves_srs_alone(kind: str) -> bool:
    """Dedicated practice mode never mutates SRS (word cards and theory cards alike)."""
    return kind == "practice"


def _is_passing_db_error(error: Exception) -> bool:
    """True for a database error that says nothing about the lesson: a dropped connection, a
    deadlock, a time-out. Those go up as they are (a 500), so the app keeps the lesson and sends
    it again; a ValueError (a 400) tells the app the lesson will never be taken, and it drops it."""
    return isinstance(error, (OperationalError, InterfaceError)) or bool(
        getattr(error, "connection_invalidated", False)
    )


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

    # A lesson the app sends again (no answer the first time) is recorded once.
    client_id = (request.client_lesson_id or "").strip() or None
    if client_id:
        recorded = _recorded_lesson_response(session, request.user_id, client_id)
        if recorded is not None:
            return recorded

    # Cards deleted since the lesson was made are left out; the rest is still recorded.
    asked_lemma_ids = {ex.lemma_id for ex in request.exercises}
    asked_script_ids = {ex.script_id for ex in request.exercises}
    lemmas_by_id = {
        lemma.id: lemma
        for lemma in session.exec(select(Lemma).where(Lemma.id.in_(asked_lemma_ids))).all()  # type: ignore[attr-defined]
    }
    lemma_script_keys = {
        (row.lemma_id, row.script_id)
        for row in session.exec(
            select(LemmaScript).where(
                LemmaScript.lemma_id.in_(asked_lemma_ids),  # type: ignore[attr-defined]
                LemmaScript.script_id.in_(asked_script_ids),  # type: ignore[attr-defined]
            )
        ).all()
    }
    exercises = [
        ex for ex in request.exercises if (ex.lemma_id, ex.script_id) in lemma_script_keys
    ]
    if len(exercises) < len(request.exercises):
        logger.info(
            "Lesson of user %s: %s exercises of deleted cards left out",
            request.user_id,
            len(request.exercises) - len(exercises),
        )

    # Calculate lesson start_time and end_time from exercises
    # Filter out discovery and summary exercises for timing calculation
    valid_exercises = [
        ex for ex in exercises
        if ex.exercise_type not in ['discovery', 'summary']
    ]

    if not valid_exercises and not request.theory_exercises and not request.symbol_exercises:
        if request.exercises and not exercises:
            return CompleteLessonResponse(
                message="Nothing to record: these cards no longer exist",
                created_exercises_count=0,
                updated_user_lemmas_count=0,
            )
        raise ValueError("No valid exercises provided (only discovery/summary exercises)")

    # The lesson is in the language of its cards (its word cards, else its first theory card,
    # else its first symbol).
    # The user's current one can differ: a lesson saved on the phone may arrive after they
    # switched language.
    card_languages = {
        lemmas_by_id[ex.lemma_id].language_code.lower() for ex in valid_exercises
    }
    if not valid_exercises:
        card_languages = _theory_learning_languages(session, request)
    if not valid_exercises and not card_languages:
        symbol_language = symbol_learning_language(request.symbol_exercises)
        card_languages = {symbol_language} if symbol_language else set()
    if len(card_languages) == 1:
        learning_language = card_languages.pop()

    # Validate learning language exists in languages table
    from app.models.models import Language
    language = session.exec(
        select(Language).where(Language.code == learning_language)
    ).first()
    if not language:
        raise ValueError(f"Invalid learning language code: {learning_language}")

    # Theory answers the user may not give (a stale card, another pair or generation) are left
    # out with a warning; the rest of the lesson is still recorded. The native language is the
    # lesson's own when the app sends it, else the user's current one.
    native_language = (request.native_language or user.lang_native or "").lower()
    theory_items = valid_theory_items(
        session, user_id=request.user_id, native=native_language,
        learning=learning_language, items=request.theory_exercises,
    )
    # Symbols that are not of the lesson's language, or no longer exist, are left out the same way.
    symbol_items = valid_symbol_items(
        user_id=request.user_id, learning=learning_language, items=request.symbol_exercises
    )
    # A lesson of theory cards or symbols only takes its times from their answers.
    timed = valid_exercises or theory_items or symbol_items
    if not timed:
        return CompleteLessonResponse(
            message=(
                "Nothing to record: these theory cards cannot be answered" if request.theory_exercises
                else "Nothing to record: these symbols cannot be answered"
            ),
            created_exercises_count=0,
            updated_user_lemmas_count=0,
        )
    lesson_start_time = min(ex.start_time for ex in timed)
    lesson_end_time = max(ex.end_time for ex in timed)

    # Create Lesson record
    lesson = Lesson(
        user_id=request.user_id,
        learning_language=learning_language,
        kind=request.kind,
        start_time=lesson_start_time,
        end_time=lesson_end_time,
        client_id=client_id,
    )
    session.add(lesson)
    try:
        session.flush()  # Flush to get the lesson ID
    except IntegrityError as e:
        session.rollback()
        if client_id:
            # The same lesson, sent twice at once: the other request recorded it.
            recorded = _recorded_lesson_response(session, request.user_id, client_id)
            if recorded is not None:
                return recorded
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

    for exercise in exercises:
        lesson_units.add((exercise.lemma_id, exercise.script_id))

    lemma_ids = {lemma_id for lemma_id, _ in lesson_units}
    script_ids = {script_id for _, script_id in lesson_units}

    existing_uls = session.exec(
        select(UserLemmaScript).where(
            UserLemmaScript.user_id == request.user_id,
            UserLemmaScript.lemma_id.in_(lemma_ids),  # type: ignore[attr-defined]
            UserLemmaScript.script_id.in_(script_ids),  # type: ignore[attr-defined]
        )
    ).all()
    user_lemma_script_map = {
        (row.lemma_id, row.script_id): row for row in existing_uls
    }

    created_uls: list[UserLemmaScript] = []
    for lemma_id, script_id in lesson_units:
        lemma = lemmas_by_id[lemma_id]
        if lemma.language_code.lower() != learning_language:
            logger.warning(
                f"Lemma {lemma_id} language {lemma.language_code} doesn't match "
                f"user {request.user_id} learning language {learning_language}"
            )

        if (lemma_id, script_id) in user_lemma_script_map:
            continue
        created = UserLemmaScript(
            user_id=request.user_id,
            lemma_id=lemma_id,
            script_id=script_id,
            leitner_bin=0,
            next_review_at=None,
        )
        session.add(created)
        created_uls.append(created)

    if created_uls:
        session.flush()
        for created in created_uls:
            user_lemma_script_map[(created.lemma_id, created.script_id)] = created

    # Create Exercise records
    created_exercises_count = 0

    for exercise_data in exercises:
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

    # Answers on theory cards (the valid ones): they advance the cards' bins.
    updated_theory_cards_count = record_theory_exercises(
        session, user_id=request.user_id, lesson=lesson, items=theory_items,
        update_srs=not _leaves_srs_alone(request.kind),
    )
    updated_symbol_cards_count = record_symbol_exercises(
        session, user_id=request.user_id, lesson=lesson, items=symbol_items,
        update_srs=not _leaves_srs_alone(request.kind),
    )

    # Flush lesson and exercise records; they commit together with the SRS updates below,
    # so a failed SRS update (or a client retry after one) cannot leave a lesson without them.
    try:
        session.flush()
        # The user's run of right answers goes on through this lesson's answers.
        record_lesson_answers(session, user, lesson.id)
        session.flush()
        # Reload from the DB as a commit would (stored times come back naive UTC, as SRS expects).
        session.expire_all()
        logger.info(
            f"Created lesson {lesson.id} with {created_exercises_count} exercises for user {request.user_id}"
        )
    except Exception as e:
        session.rollback()
        logger.error(f"Error creating lesson and exercises for user {request.user_id}: {str(e)}")
        if _is_passing_db_error(e):
            raise
        raise ValueError(f"Failed to create lesson and exercises: {str(e)}")

    # Update SRS for all affected user lemma-script rows based on exercises in this lesson
    updated_user_lemmas_count = 0
    units_to_update = set()

    # Collect all lemma_ids that had exercises created
    for exercise_data in exercises:
        if exercise_data.exercise_type not in ['discovery', 'summary']:
            units_to_update.add((exercise_data.lemma_id, exercise_data.script_id))

    completion_time = datetime.utcnow()
    uls_ids = [
        row.id
        for row in user_lemma_script_map.values()
        if row.id is not None
    ]
    lesson_exercises = session.exec(
        select(Exercise).where(Exercise.lesson_id == lesson.id)
    ).all()
    exercises_by_uls: Dict[int, list] = {}
    for exercise in lesson_exercises:
        exercises_by_uls.setdefault(exercise.user_lemma_script_id, []).append(exercise)
    for rows in exercises_by_uls.values():
        rows.sort(key=lambda item: item.end_time)

    previous_uls_ids: set[int] = set()
    if uls_ids:
        previous_uls_ids = {
            int(row)
            for row in session.exec(
                select(Exercise.user_lemma_script_id)
                .where(
                    Exercise.user_lemma_script_id.in_(uls_ids),  # type: ignore[attr-defined]
                    Exercise.lesson_id < lesson.id,  # type: ignore
                )
                .distinct()
            ).all()
            if row is not None
        }

    for unit_key in units_to_update:
        user_lemma_script = user_lemma_script_map.get(unit_key)
        if user_lemma_script:
            if _leaves_srs_alone(request.kind):
                continue
            if (
                request.kind == "learned"
                and user_lemma_script.next_review_at is not None
                and user_lemma_script.next_review_at > completion_time
            ):
                # Practice cards (not yet due) should not advance or regress SRS bins/times.
                continue
            uls_id = user_lemma_script.id
            update_srs_for_lesson_script(
                session=session,
                user_lemma_script=user_lemma_script,
                lesson_id=lesson.id,
                lesson_exercises=exercises_by_uls.get(uls_id, []) if uls_id is not None else [],
                has_previous_exercises=(
                    uls_id in previous_uls_ids if uls_id is not None else False
                ),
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
        if _is_passing_db_error(e):
            raise
        raise ValueError(f"Failed to update SRS: {str(e)}")

    if request.kind in ("learned", "new"):
        from app.services.notification_service.cards_due import (
            sync_user_due_cards_state,
        )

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
        updated_user_lemmas_count=updated_user_lemmas_count,
        updated_theory_cards_count=updated_theory_cards_count,
        updated_symbol_cards_count=updated_symbol_cards_count,
    )
