"""What the course jobs work on: the pairs that need a catalog generation."""
from __future__ import annotations

from collections import defaultdict
from collections.abc import Callable, Sequence
from typing import Any, Literal

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.theory_card import TheoryCard
from app.schemas.course import CourseCoverageRow
from app.services.ai_model_service import current_model
from app.services.course_service.catalog_store import latest_generation
from app.services.grammar_catalog_service.pair import (
    GrammarPair,
    list_user_language_pairs,
    rank_pairs_by_busyness,
    user_counts_by_pair,
)

CardState = Literal["current", "older", "missing"]
_STATE_ORDER: dict[str, int] = {"missing": 0, "older": 1, "current": 2}
_CEFR_ORDER = {level: i for i, level in enumerate(("A1", "A2", "B1", "B2", "C1", "C2"))}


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


def _state(has_content: bool, card_model: str | None, model: str) -> CardState:
    if not has_content:
        return "missing"
    return "current" if card_model == model else "older"


def card_state(card: TheoryCard, model: str) -> CardState:
    """``current``: made by ``model``; ``older``: made by another; ``missing``: no content yet."""
    return _state(card.content is not None, card.card_llm_model, model)


def _ordered(
    session: Session,
    natives: Sequence[str],
    learnings: Sequence[str],
    cefr: Sequence[str],
    state_of: Callable[[Any], CardState],
    keep_current: bool,
    where: Callable[[Any], bool] = lambda row: True,
) -> list[int]:
    """Cards of each user pair's latest generation, ``state_of(row)`` ordered: missing, then older
    (current ones last, only with ``keep_current``); within a state the lower CEFR first, then the
    pairs taking turns, busiest first, then by step. ``where`` drops rows from the list."""
    pairs = rank_pairs_by_busyness(
        session,
        [
            p
            for p in list_user_language_pairs(session)
            if (not natives or p.native in natives) and (not learnings or p.learning in learnings)
        ],
    )
    levels = {c.strip().upper() for c in cefr if c and c.strip()}
    keyed: list[tuple[tuple, int]] = []
    for place, pair in enumerate(pairs):
        generation = latest_generation(session, native=pair.native, learning=pair.learning)
        if generation is None:
            continue
        rows = session.exec(
            select(
                TheoryCard.id, TheoryCard.step, TheoryCard.cefr, TheoryCard.card_llm_model,
                TheoryCard.content, TheoryCard.image_path, TheoryCard.image_model,
            )
            .where(
                TheoryCard.native_language_code == pair.native,
                TheoryCard.learning_language_code == pair.learning,
                TheoryCard.generation == generation,
            )
            .order_by(TheoryCard.step)
        ).all()
        turns: dict[tuple[str, str], int] = defaultdict(int)
        for row in rows:
            card_id, step, level = row[0], row[1], row[2]
            if (levels and level.upper() not in levels) or not where(row):
                continue
            state = state_of(row)
            if state == "current" and not keep_current:
                continue
            turn = turns[(state, level)]
            turns[(state, level)] += 1
            keyed.append(((_STATE_ORDER[state], _CEFR_ORDER.get(level.upper(), 99), turn, place, step), int(card_id)))
    return [card_id for _key, card_id in sorted(keyed)]


def card_candidates(
    session: Session,
    *,
    natives: Sequence[str] = (),
    learnings: Sequence[str] = (),
    cefr: Sequence[str] = (),
    overwrite: bool = False,
) -> list[int]:
    """Cards of each user pair's latest generation to make, in order: missing, then older (with
    ``overwrite``, current ones last); within a state the lower CEFR first, then the pairs taking
    turns, busiest first, then by step."""
    model = current_model("text")
    return _ordered(
        session, natives, learnings, cefr,
        lambda row: _state(row[4] is not None, row[3], model), overwrite,
    )


def image_candidates(
    session: Session,
    *,
    natives: Sequence[str] = (),
    learnings: Sequence[str] = (),
    cefr: Sequence[str] = (),
    rerun: bool = False,
) -> list[int]:
    """Cards with content (of each user pair's latest generation) to give an image, in
    ``card_candidates``' order: without an image first, then (with ``rerun``) those whose image
    was made by another model than the current one."""
    model = current_model("image")

    def state(row) -> CardState:
        if not row[5]:
            return "missing"
        return "current" if row[6] == model else "older"

    return _ordered(
        session, natives, learnings, cefr, state, False,
        where=lambda row: row[4] is not None and (rerun or not row[5]),
    )


def course_coverage(session: Session) -> list[CourseCoverageRow]:
    """Per pair and CEFR level of the pair's latest generation, the cards by state and image; a
    user pair without a generation gets one empty row."""
    users = user_counts_by_pair(session)
    model = current_model("text")
    latest = {
        (n, t): g
        for n, t, g in session.exec(
            select(
                TheoryCard.native_language_code, TheoryCard.learning_language_code,
                func.max(TheoryCard.generation),
            ).group_by(TheoryCard.native_language_code, TheoryCard.learning_language_code)
        ).all()
    }
    rows: list[CourseCoverageRow] = []
    for (native, learning), generation in sorted(latest.items()):
        stem = f"{native}-{learning}"
        cards = session.exec(
            select(
                TheoryCard.cefr, TheoryCard.catalog_llm_model, TheoryCard.card_llm_model,
                TheoryCard.content, TheoryCard.image_path,
            ).where(
                TheoryCard.native_language_code == native,
                TheoryCard.learning_language_code == learning,
                TheoryCard.generation == generation,
            )
        ).all()
        by_level: dict[str, dict] = {}
        for level, catalog_model, card_model, content, image in cards:
            row = by_level.setdefault(
                level,
                {"catalog": catalog_model, "total": 0, "current": 0, "older": 0, "missing": 0, "images": 0},
            )
            row["total"] += 1
            state = _state(content is not None, card_model, model)
            row[state] += 1
            row["images"] += int(content is not None and bool(image))
        for level in sorted(by_level, key=lambda x: _CEFR_ORDER.get(x.upper(), 99)):
            r = by_level[level]
            rows.append(
                CourseCoverageRow(
                    stem=stem, native=native, learning=learning, cefr=level, generation=generation,
                    catalog_llm_model=r["catalog"], total=r["total"], current=r["current"],
                    older=r["older"], missing=r["missing"], images=r["images"], users=users.get(stem, 0),
                )
            )
    for stem, count in sorted(users.items()):
        native, learning = stem.split("-", 1)
        if (native, learning) not in latest:
            rows.append(
                CourseCoverageRow(
                    stem=stem, native=native, learning=learning, cefr="", generation=0,
                    catalog_llm_model="", total=0, current=0, older=0, missing=0, images=0, users=count,
                )
            )
    return rows
