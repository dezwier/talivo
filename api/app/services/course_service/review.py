"""Answers on theory cards in a lesson: stored as exercises, then the Leitner update."""
from datetime import datetime

from sqlmodel import Session, select

from app.models.models import Exercise, Lesson, TheoryCard, TheoryQuestion, UserTheoryCard
from app.schemas.lesson import TheoryExerciseData
from app.services.course_service.pin import pinned_generation
from app.services.srs_service import update_srs_for_theory_card


class TheoryItemNotFound(ValueError):
    """A card or question of a lesson is not one the user may answer (the API answers 400)."""


def _validated_cards(
    session: Session, user_id: int, native: str, lesson: Lesson, items: list[TheoryExerciseData]
) -> dict[int, TheoryCard]:
    cards: dict[int, TheoryCard] = {}
    generation = pinned_generation(session, user_id=user_id, native=native, learning=lesson.learning_language)
    for item in items:
        card = cards.get(item.theory_card_id) or session.get(TheoryCard, item.theory_card_id)
        if (
            card is None or card.content is None
            or card.learning_language_code != lesson.learning_language
            or card.native_language_code != native
            or card.generation != generation
        ):
            raise TheoryItemNotFound("Theory card not found")
        cards[card.id] = card
        if item.theory_question_id is not None:
            question = session.get(TheoryQuestion, item.theory_question_id)
            if question is None or question.theory_card_id != card.id:
                raise TheoryItemNotFound("Theory question not found")
    return cards


def record_theory_exercises(
    session: Session, *, user_id: int, native: str, lesson: Lesson, items: list[TheoryExerciseData],
    update_srs: bool = True,
) -> int:
    """Store the answers, advance each card once; returns how many distinct cards were updated.

    Raises TheoryItemNotFound (a ValueError) before writing anything when an item is not valid.
    Without `update_srs` (a lesson that leaves spaced repetition alone) the answers are stored as
    exercises, no deck row is created or changed, and 0 is returned. The caller commits.
    """
    if not items:
        return 0
    cards = _validated_cards(session, user_id, native, lesson, items)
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
    session.flush()
    if not update_srs:
        return 0
    for row in created:
        session.expire(row)  # reloaded as a commit would (stored times come back naive UTC)
    lesson_exercises = session.exec(select(Exercise).where(Exercise.lesson_id == lesson.id)).all()
    for deck in decks.values():
        update_srs_for_theory_card(session, deck, lesson.id, list(lesson_exercises))
    return len(decks)
