"""What the course jobs work on: the pairs that need a catalog generation."""
from __future__ import annotations

from collections.abc import Sequence

from sqlmodel import Session, select

from app.models.theory_card import TheoryCard
from app.services.ai_model_service import current_model
from app.services.course_service.catalog_store import latest_generation
from app.services.grammar_catalog_service.pair import (
    GrammarPair,
    list_user_language_pairs,
    rank_pairs_by_busyness,
)


def needs_generation(session: Session, pair: GrammarPair, *, older: bool = False) -> bool:
    """No generation yet; with ``older``, also one whose latest was not made by the current model."""
    latest = latest_generation(session, native=pair.native, learning=pair.learning)
    if latest is None:
        return True
    if not older:
        return False
    model = session.exec(
        select(TheoryCard.catalog_llm_model).where(
            TheoryCard.native_language_code == pair.native,
            TheoryCard.learning_language_code == pair.learning,
            TheoryCard.generation == latest,
        )
    ).first()
    return model != current_model("text")


def catalog_pairs(
    session: Session,
    *,
    natives: Sequence[str] = (),
    learnings: Sequence[str] = (),
    older: bool = False,
    among: Sequence[GrammarPair] | None = None,
) -> list[GrammarPair]:
    """User language pairs (or ``among``) that need a generation, busiest first, new pairs first."""
    pairs = list(among) if among is not None else list_user_language_pairs(session)
    if natives:
        pairs = [p for p in pairs if p.native in natives]
    if learnings:
        pairs = [p for p in pairs if p.learning in learnings]
    ranked = rank_pairs_by_busyness(session, pairs)
    wanted = [p for p in ranked if needs_generation(session, p, older=older)]
    fresh = [p for p in wanted if latest_generation(session, native=p.native, learning=p.learning) is None]
    return fresh + [p for p in wanted if p not in fresh]
