"""Whether a newer generation of a pair's course is ready for a learner to start."""
from typing import Optional

from sqlmodel import Session, col, func, select

from app.models.models import TheoryCard, UserTheoryCard

# A course the app shows (its Vocabulary | Theory switch) has at least this many written cards.
MIN_CARDS_FOR_COURSE = 20

# The level every learner starts in: written in full before anyone is moved.
_FIRST_LEVEL = "A1"


def reached_levels(session: Session, *, user_id: int, native: str, learning: str, generation: int) -> set[str]:
    """The CEFR levels of ``generation`` the learner has cards of; empty: no progress in it."""
    return {
        level.strip().upper()
        for level in session.exec(
            select(TheoryCard.cefr)
            .join(UserTheoryCard, col(UserTheoryCard.theory_card_id) == col(TheoryCard.id))
            .where(
                UserTheoryCard.user_id == user_id,
                TheoryCard.native_language_code == native,
                TheoryCard.learning_language_code == learning,
                TheoryCard.generation == generation,
            )
            .distinct()
        ).all()
    }


def ready_generation(
    session: Session, *, native: str, learning: str, levels: set[str], after: int = 0
) -> Optional[int]:
    """The pair's newest generation later than ``after`` that is ready: ``MIN_CARDS_FOR_COURSE``
    written cards, and every card written of A1 and of ``levels`` (those the learner reached)."""
    counts: dict[int, dict[str, tuple[int, int]]] = {}  # generation -> level -> (cards, written)
    for generation, level, cards, written in session.exec(
        select(TheoryCard.generation, TheoryCard.cefr, func.count(), func.count(col(TheoryCard.card_llm_model)))
        .where(
            TheoryCard.native_language_code == native,
            TheoryCard.learning_language_code == learning,
            TheoryCard.generation > after,
        )
        .group_by(col(TheoryCard.generation), col(TheoryCard.cefr))
    ).all():
        counts.setdefault(generation, {})[level.strip().upper()] = (cards, written)
    for generation in sorted(counts, reverse=True):
        by_level = counts[generation]
        enough = sum(written for _, written in by_level.values()) >= MIN_CARDS_FOR_COURSE
        whole = all(
            level in by_level and by_level[level][0] == by_level[level][1] for level in {_FIRST_LEVEL, *levels}
        )
        if enough and whole:
            return generation
    return None
