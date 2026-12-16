"""Answers on theory cards in a lesson: checked, stored as exercises, then the Leitner update."""
import logging
from datetime import datetime
from typing import Optional

from sqlmodel import Session, select

from app.models.models import Exercise, Lesson, TheoryCard, TheoryQuestion, UserTheoryCard
from app.schemas.lesson import TheoryExerciseData
from app.services.course_service.content import stored_content
from app.services.course_service.pin import pinned_generation
from app.services.srs_service import update_srs_for_theory_card

logger = logging.getLogger(__name__)


def _problem(
    card: Optional[TheoryCard], question: Optional[TheoryQuestion], item: TheoryExerciseData,
    *, native: str, learning: str, generation: Optional[int],
) -> Optional[str]:
    """Why the user may not answer this item, or None."""
    if item.exercise_type == "theory_question" and item.theory_question_id is None:
        return "a theory_question answer without its theory_question_id"
    if card is None:
        return "unknown card"
    if stored_content(card.id, card.content) is None:
        return "card without content"
    if card.native_language_code != native or card.learning_language_code != learning:
        return f"card of {card.native_language_code}-{card.learning_language_code}, lesson of {native}-{learning}"
    if generation is None:
        return "no pinned generation"
    if card.generation != generation:
        return f"card of generation {card.generation}, user pinned to {generation}"
    if item.theory_question_id is not None and (question is None or question.theory_card_id != card.id):
        return f"question {item.theory_question_id} is not one of this card's"
    return None


def valid_theory_items(
    session: Session, *, user_id: int, native: str, learning: str, items: list[TheoryExerciseData]
) -> list[TheoryExerciseData]:
    """The items the user may answer: a card with content of the lesson's pair in the generation
    the user is pinned to (read, never pinned here), and a question of that card. Every other item
    is left out with a warning, so one stale item never loses the rest of a lesson."""
    if not items:
        return []
    generation = pinned_generation(session, user_id=user_id, native=native, learning=learning)
    kept: list[TheoryExerciseData] = []
    for item in items:
        card = session.get(TheoryCard, item.theory_card_id)
        question = (
            session.get(TheoryQuestion, item.theory_question_id) if item.theory_question_id is not None else None
        )
        problem = _problem(card, question, item, native=native, learning=learning, generation=generation)
        if problem:
            logger.warning(
                "Lesson of user %s: theory card %s (question %s) left out: %s",
                user_id, item.theory_card_id, item.theory_question_id, problem,
            )
            continue
        kept.append(item)
    return kept


def _mark_practiced(
    session: Session, lesson: Lesson, items: list[TheoryExerciseData], decks: dict[int, UserTheoryCard]
) -> None:
    """A practice lesson's question answers (any result) mark their cards in the deck practiced;
    a card not in the deck gets no row, and the Leitner state is left alone."""
    if lesson.kind != "practice":
        return
    now = datetime.utcnow()
    for card_id in {i.theory_card_id for i in items if i.exercise_type == "theory_question"}:
        deck = decks.get(card_id)
        if deck is not None:
            deck.practiced_at = now
            session.add(deck)


def record_theory_exercises(
    session: Session, *, user_id: int, lesson: Lesson, items: list[TheoryExerciseData],
    update_srs: bool = True,
) -> int:
    """Store the answers (``valid_theory_items`` checked them), advance each card once; returns
    how many distinct cards were updated.

    Without `update_srs` (a lesson that leaves spaced repetition alone) the answers are stored as
    exercises, no deck row is created and no Leitner state changes, and 0 is returned; a practice
    lesson's question answers still set the deck rows' ``practiced_at``. The caller commits.
    """
    if not items:
        return 0
    cards = list(dict.fromkeys(item.theory_card_id for item in items))
    decks = {
        d.theory_card_id: d
        for d in session.exec(
            select(UserTheoryCard).where(
                UserTheoryCard.user_id == user_id,
                UserTheoryCard.theory_card_id.in_(list(cards)),  # type: ignore[attr-defined]
            )
        ).all()
    }
    for card_id in cards:
        if update_srs and card_id not in decks:
            decks[card_id] = UserTheoryCard(user_id=user_id, theory_card_id=card_id, leitner_bin=0)
            session.add(decks[card_id])
    session.flush()
    created: list[Exercise] = []
    for item in items:
        created.append(
            Exercise(
                lesson_id=lesson.id,
                user_theory_card_id=decks[item.theory_card_id].id if item.theory_card_id in decks else None,
                theory_question_id=item.theory_question_id, exercise_type=item.exercise_type,
                result=item.result, start_time=item.start_time, end_time=item.end_time,
            )
        )
    session.add_all(created)
    _mark_practiced(session, lesson, items, decks)
    session.flush()
    if not update_srs:
        return 0
    for row in created:
        session.expire(row)  # reloaded as a commit would (stored times come back naive UTC)
    lesson_exercises = session.exec(select(Exercise).where(Exercise.lesson_id == lesson.id)).all()
    for deck in decks.values():
        update_srs_for_theory_card(session, deck, lesson.id, list(lesson_exercises))
    return len(decks)
