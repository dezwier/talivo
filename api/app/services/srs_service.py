"""SRS (Spaced Repetition System) service for lesson-based Leitner updates."""
from collections import defaultdict
from datetime import datetime, timedelta
from typing import Optional, Protocol, Sequence

from sqlmodel import Session, select

from app.models.exercise import Exercise
from app.models.lesson import Lesson
from app.models.user_lemma_script import UserLemmaScript
from app.models.user_theory_card import UserTheoryCard
from app.services.platform_config import (
    get_leitner_graduation_bin,
    get_leitner_review_interval_hours_for_bin,
)


class LeitnerProgress(Protocol):
    """Leitner state shared by UserLemmaScript and UserTheoryCard."""

    leitner_bin: int
    last_review_time: Optional[datetime]
    next_review_at: Optional[datetime]
    graduated_at: Optional[datetime]


def apply_leitner(
    progress: LeitnerProgress,
    results: Sequence[str],
    end_time: datetime,
    *,
    is_new: bool,
) -> None:
    """The one Leitner rule: new -> bin 1; fail -2 (min 1); hint stays; all success +1."""
    if is_new:
        interval_hours = get_leitner_review_interval_hours_for_bin(1)
        progress.leitner_bin = 1
        progress.last_review_time = end_time
        progress.next_review_at = end_time + timedelta(hours=interval_hours)
        return

    current_bin = progress.leitner_bin if progress.leitner_bin is not None else 0
    current_next_review_at = progress.next_review_at

    should_update = (
        True if current_next_review_at is None else end_time >= current_next_review_at
    )
    if not should_update:
        return

    progress.last_review_time = end_time

    has_fail = any(result == "fail" for result in results)
    has_hint = any(result == "hint" for result in results)
    all_success = all(result == "success" for result in results)

    if has_fail:
        new_bin = max(1, current_bin - 2)
    elif has_hint:
        new_bin = current_bin
    elif all_success:
        new_bin = current_bin + 1
    else:
        new_bin = current_bin

    progress.leitner_bin = new_bin
    graduation_bin = get_leitner_graduation_bin()
    if new_bin >= graduation_bin and getattr(progress, "graduated_at", None) is None:
        progress.graduated_at = end_time

    interval_hours = get_leitner_review_interval_hours_for_bin(new_bin)
    progress.next_review_at = end_time + timedelta(hours=interval_hours)


def update_srs_for_lesson_script(
    session: Session,
    user_lemma_script: UserLemmaScript,
    lesson_id: int,
    *,
    lesson_exercises: Optional[list[Exercise]] = None,
    has_previous_exercises: Optional[bool] = None,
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
    apply_leitner(
        user_lemma_script,
        [ex.result for ex in lesson_exercises],
        last_exercise_end_time,
        is_new=is_new,
    )


def update_srs_for_theory_card(
    session: Session,
    user_card: UserTheoryCard,
    lesson_id: int,
    lesson_exercises: list[Exercise],
) -> None:
    """Theory-card SRS update from the card's exercises in one lesson (same rule as word cards).

    Seeing the rule again (``theory_discovery``) of a card already in the deck (bin > 0) is stored
    but is no Leitner result: only its answers move the bin."""
    card_exercises = [
        ex for ex in lesson_exercises
        if ex.user_theory_card_id == user_card.id
        and not (ex.exercise_type == "theory_discovery" and (user_card.leitner_bin or 0) > 0)
    ]
    if not card_exercises:
        return
    earlier = session.exec(
        select(Exercise.id).where(
            Exercise.user_theory_card_id == user_card.id,
            Exercise.lesson_id != lesson_id,
        )
    ).first()
    apply_leitner(
        user_card,
        [ex.result for ex in card_exercises],
        max(ex.end_time for ex in card_exercises),
        is_new=earlier is None and user_card.leitner_bin == 0,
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
            if lesson.kind == "practice":
                # Live completion never applies practice lessons to SRS (lesson_service.completion).
                continue
            # A lesson without exercises for this row changes nothing (update_srs_for_lesson_script
            # returns at once), so only the row's own lessons are replayed.
            if lesson.id not in uls_lesson_ids:
                continue
            lesson_exercises = exercises_by_uls_lesson[(row.id, lesson.id)]
            update_srs_for_lesson_script(
                session=session,
                user_lemma_script=row,
                lesson_id=lesson.id,
                lesson_exercises=lesson_exercises,
                has_previous_exercises=any(
                    existing_lesson_id < lesson.id for existing_lesson_id in uls_lesson_ids
                ),
            )
        processed += 1

    return processed
