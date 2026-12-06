"""SRS (Spaced Repetition System) service for lesson-based Leitner updates."""
from collections import defaultdict
from datetime import timedelta
from typing import Optional

from sqlmodel import Session, select

from app.models.exercise import Exercise
from app.models.lemma import Lemma
from app.models.lesson import Lesson
from app.models.user_lemma_script import UserLemmaScript
from app.services.cefr_progress_service.awards import award_vocabulary_srs_xp
from app.services.cefr_progress_service.xp_store import ensure_xp_initialized
from app.services.platform_config import (
    get_leitner_graduation_bin,
    get_leitner_review_interval_hours_for_bin,
)


def update_srs_for_lesson_script(
    session: Session,
    user_lemma_script: UserLemmaScript,
    lesson_id: int,
    *,
    lesson_exercises: Optional[list[Exercise]] = None,
    has_previous_exercises: Optional[bool] = None,
    award_xp: bool = True,
) -> None:
    """
    Script-level SRS update based on exercises in one lesson.

    Mirrors update_srs_for_lesson(), but keyed by Exercise.user_lemma_script_id.
    Callers that already loaded exercises can pass ``lesson_exercises`` and
    ``has_previous_exercises`` to avoid per-unit queries.
    """
    if lesson_exercises is None:
        lesson_exercises = session.exec(
            select(Exercise)
            .where(
                Exercise.user_lemma_script_id == user_lemma_script.id,
                Exercise.lesson_id == lesson_id,
            )
            .order_by(Exercise.end_time)  # type: ignore
        ).all()

    if not lesson_exercises:
        return

    last_exercise_end_time = max(ex.end_time for ex in lesson_exercises)
    lemma = session.get(Lemma, user_lemma_script.lemma_id)
    language_code = (lemma.language_code if lemma is not None else "") or ""
    if award_xp and language_code and user_lemma_script.user_id is not None:
        ensure_xp_initialized(
            session,
            user_id=int(user_lemma_script.user_id),
            language_code=language_code,
        )

    if has_previous_exercises is None:
        previous_exercises = session.exec(
            select(Exercise)
            .where(
                Exercise.user_lemma_script_id == user_lemma_script.id,
                Exercise.lesson_id < lesson_id,  # type: ignore
            )
        ).first()
        is_new = previous_exercises is None and user_lemma_script.leitner_bin == 0
    else:
        is_new = (not has_previous_exercises) and user_lemma_script.leitner_bin == 0
    if is_new:
        interval_hours = get_leitner_review_interval_hours_for_bin(1)
        user_lemma_script.leitner_bin = 1
        user_lemma_script.last_review_time = last_exercise_end_time
        user_lemma_script.next_review_at = last_exercise_end_time + timedelta(
            hours=interval_hours
        )
        if award_xp:
            award_vocabulary_srs_xp(
                session,
                user_lemma_script=user_lemma_script,
                language_code=language_code,
                first_learn=True,
                bin_increased=False,
                graduated=False,
            )
        return

    current_bin = (
        user_lemma_script.leitner_bin
        if user_lemma_script.leitner_bin is not None
        else 0
    )
    current_next_review_at = user_lemma_script.next_review_at

    should_update = (
        True
        if current_next_review_at is None
        else last_exercise_end_time >= current_next_review_at
    )
    if not should_update:
        return

    user_lemma_script.last_review_time = last_exercise_end_time

    has_fail = any(ex.result == "fail" for ex in lesson_exercises)
    has_hint = any(ex.result == "hint" for ex in lesson_exercises)
    all_success = all(ex.result == "success" for ex in lesson_exercises)

    if has_fail:
        new_bin = max(1, current_bin - 2)
    elif has_hint:
        new_bin = current_bin
    elif all_success:
        new_bin = current_bin + 1
    else:
        new_bin = current_bin

    was_graduated = getattr(user_lemma_script, "graduated_at", None) is not None
    user_lemma_script.leitner_bin = new_bin
    graduation_bin = get_leitner_graduation_bin()
    if (
        new_bin >= graduation_bin
        and getattr(user_lemma_script, "graduated_at", None) is None
    ):
        user_lemma_script.graduated_at = last_exercise_end_time

    interval_hours = get_leitner_review_interval_hours_for_bin(new_bin)
    user_lemma_script.next_review_at = last_exercise_end_time + timedelta(
        hours=interval_hours
    )

    if award_xp:
        award_vocabulary_srs_xp(
            session,
            user_lemma_script=user_lemma_script,
            language_code=language_code,
            first_learn=False,
            bin_increased=new_bin > current_bin,
            graduated=(
                getattr(user_lemma_script, "graduated_at", None) is not None
                and not was_graduated
            ),
            previous_bin=current_bin,
        )


def recompute_user_lemma_script_srs(
    session: Session,
    user_id: int,
    lemma_id: Optional[int] = None,
) -> int:
    """Recompute script-level SRS from exercise history."""
    lessons = session.exec(
        select(Lesson).where(Lesson.user_id == user_id).order_by(Lesson.end_time)  # type: ignore
    ).all()
    if not lessons:
        return 0

    query = select(UserLemmaScript).where(UserLemmaScript.user_id == user_id)
    if lemma_id is not None:
        query = query.where(UserLemmaScript.lemma_id == lemma_id)
    user_lemma_scripts = session.exec(query).all()
    if not user_lemma_scripts:
        return 0

    # Reset before replaying lesson history.
    for row in user_lemma_scripts:
        row.leitner_bin = 0
        row.last_review_time = None
        row.next_review_at = None
        row.graduated_at = None
        session.add(row)
    session.flush()

    uls_ids = [row.id for row in user_lemma_scripts if row.id is not None]
    exercises = session.exec(
        select(Exercise).where(Exercise.user_lemma_script_id.in_(uls_ids))  # type: ignore[attr-defined]
    ).all() if uls_ids else []

    exercises_by_uls_lesson: dict[tuple[int, int], list[Exercise]] = defaultdict(list)
    lesson_ids_by_uls: dict[int, set[int]] = defaultdict(set)
    uls_with_any: set[int] = set()
    for exercise in exercises:
        uls_with_any.add(exercise.user_lemma_script_id)
        if exercise.lesson_id is None:
            continue
        exercises_by_uls_lesson[(exercise.user_lemma_script_id, exercise.lesson_id)].append(
            exercise
        )
        lesson_ids_by_uls[exercise.user_lemma_script_id].add(exercise.lesson_id)
    for rows in exercises_by_uls_lesson.values():
        rows.sort(key=lambda item: item.end_time)

    processed = 0
    for row in user_lemma_scripts:
        if row.id is None or row.id not in uls_with_any:
            continue
        uls_lesson_ids = lesson_ids_by_uls.get(row.id, set())
        for lesson in lessons:
            lesson_exercises = exercises_by_uls_lesson.get((row.id, lesson.id), [])
            update_srs_for_lesson_script(
                session=session,
                user_lemma_script=row,
                lesson_id=lesson.id,
                lesson_exercises=lesson_exercises,
                has_previous_exercises=any(
                    existing_lesson_id < lesson.id for existing_lesson_id in uls_lesson_ids
                ),
                award_xp=False,
            )
        processed += 1

    return processed
