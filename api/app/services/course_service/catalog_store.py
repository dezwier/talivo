"""Storing a course catalog generation, whether one has its levels' exact size, and the pairs
whose last catalog run failed."""
from __future__ import annotations

from datetime import datetime
from typing import Optional

from sqlalchemy import delete, func, or_
from sqlmodel import Session, col, select

from app.llm_config.versions import catalog_version
from app.models.course_catalog_failure import CourseCatalogFailure
from app.models.exercise import Exercise
from app.models.theory_card import TheoryCard
from app.models.theory_question import TheoryQuestion
from app.models.user_course import UserCourse
from app.models.user_theory_card import UserTheoryCard
from app.services.course_service.catalog_prompt import LEVEL_COUNTS, LEVELS


def latest_generation(session: Session, *, native: str, learning: str) -> Optional[int]:
    return session.exec(
        select(func.max(TheoryCard.generation)).where(
            TheoryCard.native_language_code == native,
            TheoryCard.learning_language_code == learning,
        )
    ).one()


def store_generation(
    session: Session,
    *,
    native: str,
    learning: str,
    entries: list[tuple[str, str, str, str, str | None]],
    llm_model: str,
) -> int:
    """Add the entries (name, description, example, cefr, repetition) as the pair's next
    generation, in order."""
    generation = (latest_generation(session, native=native, learning=learning) or 0) + 1
    for step, (name, description, example, cefr, repetition) in enumerate(entries, start=1):
        session.add(
            TheoryCard(
                native_language_code=native,
                learning_language_code=learning,
                generation=generation,
                step=step,
                name=name,
                cefr=cefr,
                scope=description,
                example=example,
                repetition=repetition,
                catalog_llm_model=llm_model,
                catalog_prompt_version=catalog_version(cefr),
            )
        )
    session.flush()
    return generation


def drop_replaced_generations(
    session: Session, *, native: str, learning: str, generation: int, model: str
) -> list[int]:
    """Delete the pair's generations before ``generation`` that ``model`` made too: the new one
    replaces them. With them goes what hangs on their cards: questions, learners' deck rows, the
    exercises on either, and the pins on those generations (a learner then starts the new one once
    it has a made card, as a new learner). Another model's generation stays for its learners.
    Returns the generations deleted; the caller commits."""
    old = sorted(
        session.exec(
            select(TheoryCard.generation)
            .where(
                TheoryCard.native_language_code == native,
                TheoryCard.learning_language_code == learning,
                TheoryCard.generation < generation,
                TheoryCard.catalog_llm_model == model,
            )
            .distinct()
        ).all()
    )
    if not old:
        return []
    cards = select(TheoryCard.id).where(
        TheoryCard.native_language_code == native,
        TheoryCard.learning_language_code == learning,
        col(TheoryCard.generation).in_(old),
    )
    decks = select(UserTheoryCard.id).where(col(UserTheoryCard.theory_card_id).in_(cards))
    questions = select(TheoryQuestion.id).where(col(TheoryQuestion.theory_card_id).in_(cards))
    session.exec(  # type: ignore[call-overload]
        delete(Exercise).where(
            or_(col(Exercise.user_theory_card_id).in_(decks), col(Exercise.theory_question_id).in_(questions))
        )
    )
    session.exec(delete(UserTheoryCard).where(col(UserTheoryCard.theory_card_id).in_(cards)))  # type: ignore[call-overload]
    session.exec(delete(TheoryQuestion).where(col(TheoryQuestion.theory_card_id).in_(cards)))  # type: ignore[call-overload]
    session.exec(  # type: ignore[call-overload]
        delete(UserCourse).where(
            UserCourse.native_language_code == native,
            UserCourse.learning_language_code == learning,
            col(UserCourse.generation).in_(old),
        )
    )
    session.exec(  # type: ignore[call-overload]
        delete(TheoryCard).where(
            TheoryCard.native_language_code == native,
            TheoryCard.learning_language_code == learning,
            col(TheoryCard.generation).in_(old),
        )
    )
    return old


def live_generations(session: Session, *, native: str, learning: str) -> list[int]:
    """The pair's latest generation and every older one a user is pinned to."""
    latest = latest_generation(session, native=native, learning=learning)
    if latest is None:
        return []
    pinned = session.exec(
        select(UserCourse.generation)
        .where(UserCourse.native_language_code == native, UserCourse.learning_language_code == learning)
        .distinct()
    ).all()
    return sorted({latest, *(int(g) for g in pinned)})


def generation_level_counts(session: Session, *, native: str, learning: str, generation: int) -> dict[str, int]:
    """Cards per CEFR level of one generation."""
    return {
        level: int(n)
        for level, n in session.exec(
            select(TheoryCard.cefr, func.count())
            .where(
                TheoryCard.native_language_code == native,
                TheoryCard.learning_language_code == learning,
                TheoryCard.generation == generation,
            )
            .group_by(TheoryCard.cefr)
        ).all()
    }


def fits_levels(counts: dict[str, int]) -> bool:
    """Exactly ``LEVEL_COUNTS`` cards in every level, and no card outside them."""
    return counts == {level: LEVEL_COUNTS[level] for level in LEVELS}


def _failure(session: Session, native: str, learning: str) -> Optional[CourseCatalogFailure]:
    return session.exec(
        select(CourseCatalogFailure).where(
            CourseCatalogFailure.native_language_code == native,
            CourseCatalogFailure.learning_language_code == learning,
        )
    ).first()


def note_catalog_failure(session: Session, *, native: str, learning: str, now: datetime) -> None:
    """Remember that the pair's catalog failed at ``now`` (the caller commits)."""
    row = _failure(session, native, learning) or CourseCatalogFailure(
        native_language_code=native, learning_language_code=learning
    )
    row.failed_at = now
    session.add(row)


def clear_catalog_failure(session: Session, *, native: str, learning: str) -> None:
    """Forget the pair's failure once its catalog is made (the caller commits)."""
    row = _failure(session, native, learning)
    if row is not None:
        session.delete(row)


def recently_failed_pairs(session: Session, *, since: datetime) -> set[tuple[str, str]]:
    """(native, learning) of the pairs whose catalog failed after ``since``."""
    return {
        (n, t)
        for n, t in session.exec(
            select(CourseCatalogFailure.native_language_code, CourseCatalogFailure.learning_language_code)
            .where(CourseCatalogFailure.failed_at > since)
        ).all()
    }
