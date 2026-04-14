"""
SRS (Spaced Repetition System) service implementing the Leitner system.

This service handles updating user lemma-script progress based on exercise results.
"""
from datetime import datetime, timedelta
from typing import Optional
from sqlmodel import Session, select
from app.models.user_lemma_script import UserLemmaScript
from app.models.exercise import Exercise
from app.models.lesson import Lesson


# Leitner bin review intervals in days
# Bin 0 = 1 day, Bin 1 = 2 days, Bin 2 = 4 days, Bin 3 = 8 days, Bin 4 = 16 days, Bin 5 = 32 days
LEITNER_INTERVALS = [1, 2, 4, 8, 16, 32]
MAX_BIN = 5
MIN_BIN = 0


def calculate_fibonacci_interval(bin_number: int, interval_start_hours: int) -> int:
    """
    Calculate review interval in hours using Fibonacci sequence.
    
    Fibonacci intervals starting from interval_start_hours:
    Bin 1 = interval_start_hours, Bin 2 = interval_start_hours, 
    Bin 3 = 2*interval_start_hours, Bin 4 = 3*interval_start_hours, etc.
    
    Example with interval_start_hours=23: Bin 1=23h, Bin 2=23h, Bin 3=46h, Bin 4=69h, Bin 5=115h, etc.
    
    Args:
        bin_number: Current bin number (1-based, minimum 1)
        interval_start_hours: Starting interval in hours (e.g., 23)
    
    Returns:
        Interval in hours
    """
    # Ensure bin_number is at least 1
    bin_number = max(1, bin_number)
    
    # Fibonacci sequence starting from [interval_start_hours, interval_start_hours]
    # For bins 1-7 with start=23: [23, 23, 46, 69, 115, 184, 299]
    if bin_number == 1:
        return interval_start_hours
    elif bin_number == 2:
        return interval_start_hours
    
    # Generate Fibonacci sequence starting from [interval_start_hours, interval_start_hours]
    fib_prev = interval_start_hours  # F(1) = interval_start_hours
    fib_curr = interval_start_hours  # F(2) = interval_start_hours
    
    # Calculate up to the requested bin
    for _ in range(3, bin_number + 1):
        fib_next = fib_prev + fib_curr
        fib_prev = fib_curr
        fib_curr = fib_next
    
    return fib_curr


def calculate_next_review_at(leitner_bin: int, base_time: datetime = None) -> datetime:
    """
    Calculate the next review time based on the Leitner bin.
    
    Args:
        leitner_bin: Current Leitner bin (0-5)
        base_time: Base time to calculate from (defaults to now)
    
    Returns:
        Datetime for next review
    """
    if base_time is None:
        base_time = datetime.utcnow()
    
    # Clamp bin to valid range
    bin_index = max(MIN_BIN, min(MAX_BIN, leitner_bin))
    
    # Get interval in days
    interval_days = LEITNER_INTERVALS[bin_index]
    
    return base_time + timedelta(days=interval_days)


def update_leitner_bin(current_bin: int, exercise_result: str) -> int:
    """
    Update Leitner bin based on exercise result.
    
    Args:
        current_bin: Current Leitner bin (0-5)
        exercise_result: Exercise result ('success', 'hint', or 'fail')
    
    Returns:
        New Leitner bin
    """
    # Clamp current bin to valid range
    current_bin = max(MIN_BIN, min(MAX_BIN, current_bin))
    
    if exercise_result == 'success':
        # Success: move up one bin (max bin 5)
        return min(MAX_BIN, current_bin + 1)
    elif exercise_result == 'hint':
        # Hint: stay in same bin (no change)
        return current_bin
    elif exercise_result == 'fail':
        # Failure: move down one bin (min bin 0)
        return max(MIN_BIN, current_bin - 1)
    else:
        # Unknown result: no change
        return current_bin


def update_srs_for_lesson_script(
    session: Session,
    user_lemma_script: UserLemmaScript,
    lesson_id: int,
    interval_start_hours: int = 23,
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
        user_lemma_script.leitner_bin = 1
        user_lemma_script.last_review_time = last_exercise_end_time
        user_lemma_script.next_review_at = last_exercise_end_time + timedelta(
            hours=interval_start_hours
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
    if new_bin >= 10 and getattr(user_lemma_script, "graduated_at", None) is None:
        user_lemma_script.graduated_at = last_exercise_end_time

    interval_hours = calculate_fibonacci_interval(new_bin, interval_start_hours)
    user_lemma_script.next_review_at = last_exercise_end_time + timedelta(
        hours=interval_hours
    )


def recompute_user_lemma_script_srs(
    session: Session,
    user_id: int,
    lemma_id: Optional[int] = None,
    interval_start_hours: int = 23,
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
                interval_start_hours=interval_start_hours,
            )
        processed += 1

    return processed


