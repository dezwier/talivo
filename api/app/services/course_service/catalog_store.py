"""Storing a course catalog generation, fitting one to its levels' exact size, and the pairs whose
last catalog run failed."""
from __future__ import annotations

from datetime import datetime
from typing import Optional

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.course_catalog_failure import CourseCatalogFailure
from app.models.theory_card import TheoryCard
from app.models.user_course import UserCourse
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
    entries: list[tuple[str, str, str, str]],
    llm_model: str,
) -> int:
    """Add the entries (name, description, example, cefr) as the pair's next generation, in order."""
    generation = (latest_generation(session, native=native, learning=learning) or 0) + 1
    for step, (name, description, example, cefr) in enumerate(entries, start=1):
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
                catalog_llm_model=llm_model,
            )
        )
    session.flush()
    return generation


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


def generations_to_fit(session: Session, *, native: str, learning: str) -> list[int]:
    """The pair's live generations (``live_generations``) whose levels are not exactly their size."""
    return [
        g
        for g in live_generations(session, native=native, learning=learning)
        if not fits_levels(generation_level_counts(session, native=native, learning=learning, generation=g))
    ]


def generation_cards(session: Session, *, native: str, learning: str, generation: int) -> list[TheoryCard]:
    """One generation's cards, in path order."""
    return list(
        session.exec(
            select(TheoryCard)
            .where(
                TheoryCard.native_language_code == native,
                TheoryCard.learning_language_code == learning,
                TheoryCard.generation == generation,
            )
            .order_by(TheoryCard.step, TheoryCard.id)
        ).all()
    )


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
