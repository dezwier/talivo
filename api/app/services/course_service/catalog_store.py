"""Storing a course catalog generation."""
from __future__ import annotations

from typing import Optional

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.theory_card import TheoryCard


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
