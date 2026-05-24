"""SRS (Spaced Repetition System) service for lesson-based Leitner updates."""
from datetime import timedelta
from typing import Optional

from sqlmodel import Session, select

from app.models.user_lemma_script import UserLemmaScript
from app.models.exercise import Exercise
from app.models.lesson import Lesson
from app.services.platform_config import (
    get_leitner_graduation_bin,
    get_leitner_review_interval_hours_for_bin,
)


def update_srs_for_lesson_script(
    session: Session,
    user_lemma_script: UserLemmaScript,
    lesson_id: int,
) -> None:
    """
    Script-level SRS update based on exercises in one lesson.

    Mirrors update_srs_for_lesson(), but keyed by Exercise.user_lemma_script_id.
    """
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

    previous_exercises = session.exec(
        select(Exercise)
        .where(
            Exercise.user_lemma_script_id == user_lemma_script.id,
            Exercise.lesson_id < lesson_id,  # type: ignore
        )
    ).first()

    is_new = previous_exercises is None and user_lemma_script.leitner_bin == 0
    if is_new:
        interval_hours = get_leitner_review_interval_hours_for_bin(1)
        user_lemma_script.leitner_bin = 1
        user_lemma_script.last_review_time = last_exercise_end_time
        user_lemma_script.next_review_at = last_exercise_end_time + timedelta(
            hours=interval_hours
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

    processed = 0
    for row in user_lemma_scripts:
        has_any = session.exec(
            select(Exercise.id).where(Exercise.user_lemma_script_id == row.id).limit(1)
        ).first()
        if has_any is None:
            continue
        for lesson in lessons:
            update_srs_for_lesson_script(
                session=session,
                user_lemma_script=row,
                lesson_id=lesson.id,
            )
        processed += 1

    return processed


