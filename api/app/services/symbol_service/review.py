"""Answers on symbols in a lesson: checked, stored as exercises, then the Leitner update."""
import logging
from typing import Optional

from sqlmodel import Session, select

from app.models.models import Exercise, Lesson, UserSymbolCard
from app.schemas.lesson import SymbolExerciseData
from app.services.srs_service import update_srs_for_symbol_card
from app.services.symbol_service.content import _code, symbol

logger = logging.getLogger(__name__)


def symbol_learning_language(items: list[SymbolExerciseData]) -> Optional[str]:
    """The language of the first item whose symbol exists: a lesson of symbols only is in it."""
    for item in items:
        if symbol(item.language_code, item.symbol_key) is not None:
            return _code(item.language_code)
    return None


def valid_symbol_items(
    *, user_id: int, learning: str, items: list[SymbolExerciseData]
) -> list[SymbolExerciseData]:
    """The items of the lesson's learning language whose key is a symbol of it. Every other item
    is left out with a warning, so one stale item never loses the rest of a lesson."""
    kept: list[SymbolExerciseData] = []
    for item in items:
        language = _code(item.language_code)
        if language != learning:
            problem = f"symbol of {language}, lesson of {learning}"
        elif symbol(language, item.symbol_key) is None:
            problem = "unknown symbol"
        else:
            kept.append(item)
            continue
        logger.warning(
            "Lesson of user %s: symbol %s (%s) left out: %s", user_id, item.symbol_key, language, problem
        )
    return kept


def record_symbol_exercises(
    session: Session, *, user_id: int, lesson: Lesson, items: list[SymbolExerciseData],
    update_srs: bool = True,
) -> int:
    """Store the answers (``valid_symbol_items`` checked them), advance each symbol once; returns
    how many distinct symbols were updated.

    Without `update_srs` (a lesson that leaves spaced repetition alone) the answers are stored as
    exercises, no deck row is created and no Leitner state changes, and 0 is returned. The caller
    commits.
    """
    if not items:
        return 0
    language = lesson.learning_language
    keys = list(dict.fromkeys(item.symbol_key for item in items))
    cards = {
        c.symbol_key: c
        for c in session.exec(
            select(UserSymbolCard).where(
                UserSymbolCard.user_id == user_id,
                UserSymbolCard.language_code == language,
                UserSymbolCard.symbol_key.in_(keys),  # type: ignore[attr-defined]
            )
        ).all()
    }
    for key in keys:
        if update_srs and key not in cards:
            cards[key] = UserSymbolCard(user_id=user_id, language_code=language, symbol_key=key, leitner_bin=0)
            session.add(cards[key])
    session.flush()
    created = [
        Exercise(
            lesson_id=lesson.id,
            user_symbol_card_id=cards[item.symbol_key].id if item.symbol_key in cards else None,
            exercise_type=item.exercise_type, result=item.result,
            start_time=item.start_time, end_time=item.end_time,
        )
        for item in items
    ]
    session.add_all(created)
    session.flush()
    if not update_srs:
        return 0
    for row in created:
        session.expire(row)  # reloaded as a commit would (stored times come back naive UTC)
    lesson_exercises = session.exec(select(Exercise).where(Exercise.lesson_id == lesson.id)).all()
    for card in cards.values():
        update_srs_for_symbol_card(session, card, lesson.id, list(lesson_exercises))
    return len(cards)
