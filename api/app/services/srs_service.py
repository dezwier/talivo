"""SRS (Spaced Repetition System) service for lesson-based Leitner updates."""
from collections import defaultdict
from datetime import datetime, timedelta
from typing import Optional, Protocol, Sequence

from sqlmodel import Session, select

from app.models.exercise import Exercise
from app.models.lesson import Lesson
from app.models.user_lemma_script import UserLemmaScript
from app.models.user_symbol_card import UserSymbolCard
from app.models.user_theory_card import UserTheoryCard
from app.services.platform_config import (
    get_leitner_graduation_bin,
    get_leitner_review_interval_hours_for_bin,
)


class LeitnerProgress(Protocol):
    """Leitner state shared by UserLemmaScript, UserTheoryCard and UserSymbolCard."""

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


def update_srs_for_symbol_card(
    session: Session,
    user_card: UserSymbolCard,
    lesson_id: int,
    lesson_exercises: list[Exercise],
) -> None:
    """Symbol-card SRS update from the card's exercises in one lesson (same rule as word cards).

    Seeing the symbol again (``symbol_discovery``) of a card already in the deck (bin > 0) is
    stored but is no Leitner result: only its answers move the bin."""
    card_exercises = [
        ex for ex in lesson_exercises
        if ex.user_symbol_card_id == user_card.id
        and not (ex.exercise_type == "symbol_discovery" and (user_card.leitner_bin or 0) > 0)
    ]
    if not card_exercises:
        return
    earlier = session.exec(
        select(Exercise.id).where(
            Exercise.user_symbol_card_id == user_card.id,
            Exercise.lesson_id != lesson_id,
        )
    ).first()
    apply_leitner(
        user_card,
        [ex.result for ex in card_exercises],
        max(ex.end_time for ex in card_exercises),
        is_new=earlier is None and user_card.leitner_bin == 0,
    )
