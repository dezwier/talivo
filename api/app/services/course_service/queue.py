"""What the course jobs work on: the pairs that need a catalog generation."""
from __future__ import annotations

from collections import defaultdict
from collections.abc import Callable, Sequence
from datetime import datetime, timedelta
from typing import Any, Literal, Optional

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.theory_card import TheoryCard
from app.models.user_course import UserCourse
from app.schemas.course import CourseCoverageRow
from app.services.ai_model_service import current_model
from app.services.course_service.catalog_store import latest_generation, recently_failed_pairs
from app.services.course_service.pairs import (
    CoursePair,
    list_user_language_pairs,
    rank_pairs_by_busyness,
    user_counts_by_pair,
)

CardState = Literal["current", "older", "missing"]
_STATE_ORDER: dict[str, int] = {"missing": 0, "older": 1, "current": 2}
_CEFR_ORDER = {level: i for i, level in enumerate(("A1", "A2", "B1", "B2", "C1", "C2"))}
RECENT_FAILURE = timedelta(days=7)  # work that failed within this goes after all other work


def _failed_recently(failed_at: Optional[datetime], now: datetime) -> bool:
    return failed_at is not None and failed_at > now - RECENT_FAILURE


def needs_generation(session: Session, pair: CoursePair, *, older: bool = False) -> bool:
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
    among: Sequence[CoursePair] | None = None,
) -> list[CoursePair]:
    """User language pairs (or ``among``) that need a generation, busiest first, new pairs first;
    pairs whose catalog failed within ``RECENT_FAILURE`` go last."""
    pairs = list(among) if among is not None else list_user_language_pairs(session)
    if natives:
        pairs = [p for p in pairs if p.native in natives]
    if learnings:
        pairs = [p for p in pairs if p.learning in learnings]
    ranked = rank_pairs_by_busyness(session, pairs)
    wanted = [p for p in ranked if needs_generation(session, p, older=older)]
    fresh = [p for p in wanted if latest_generation(session, native=p.native, learning=p.learning) is None]
    ordered = fresh + [p for p in wanted if p not in fresh]
    failed = recently_failed_pairs(session, since=datetime.utcnow() - RECENT_FAILURE)
    return [p for p in ordered if (p.native, p.learning) not in failed] + [
        p for p in ordered if (p.native, p.learning) in failed
    ]


def _state(has_content: bool, card_model: str | None, model: str) -> CardState:
    if not has_content:
        return "missing"
    return "current" if card_model == model else "older"


def card_state(card: TheoryCard, model: str) -> CardState:
    """``current``: made by ``model``; ``older``: made by another; ``missing``: not made yet."""
    return _state(card.card_llm_model is not None, card.card_llm_model, model)


def card_is_current(card: TheoryCard) -> bool:
    """Made by the current text model (an admin run by ids leaves it alone)."""
    return card_state(card, current_model("text")) == "current"


def image_is_current(card: TheoryCard) -> bool:
    """The card's image was made by the current image model."""
    return bool(card.image_path) and card.image_model == current_model("image")


def _generations(session: Session, native: str, learning: str) -> list[int]:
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


def _ordered(
    session: Session,
    natives: Sequence[str],
    learnings: Sequence[str],
    cefr: Sequence[str],
    state_of: Callable[[Any], CardState],
    failed_at: Callable[[Any], Optional[datetime]],
    keep_current: bool,
    where: Callable[[Any], bool] = lambda row: True,
    latest_only: bool = False,
) -> list[int]:
    """Cards of each user pair's latest generation and of the older ones users are pinned to,
    ``state_of(row)`` ordered: missing, then older (current ones last, only with ``keep_current``);
    within a state the lower CEFR first, then the pairs taking turns, busiest first, then by step.
    Cards whose ``failed_at(row)`` is within ``RECENT_FAILURE`` go after all others, in the same
    order. ``where`` drops rows from the list; ``latest_only`` leaves the pinned older generations
    out."""
    pairs = rank_pairs_by_busyness(
        session,
        [
            p
            for p in list_user_language_pairs(session)
            if (not natives or p.native in natives) and (not learnings or p.learning in learnings)
        ],
    )
    levels = {c.strip().upper() for c in cefr if c and c.strip()}
    now = datetime.utcnow()
    keyed: list[tuple[tuple, int]] = []
    for place, pair in enumerate(pairs):
        generations = _generations(session, pair.native, pair.learning)
        if latest_only:
            generations = generations[-1:]
        if not generations:
            continue
        rows = session.exec(
            select(
                TheoryCard.id, TheoryCard.step, TheoryCard.cefr, TheoryCard.card_llm_model,
                TheoryCard.image_path, TheoryCard.image_model, TheoryCard.card_failed_at,
                TheoryCard.image_failed_at,
            )
            .where(
                TheoryCard.native_language_code == pair.native,
                TheoryCard.learning_language_code == pair.learning,
                TheoryCard.generation.in_(generations),  # type: ignore[attr-defined]
            )
            .order_by(TheoryCard.step, TheoryCard.generation)
        ).all()
        turns: dict[tuple[str, str], int] = defaultdict(int)
        for row in rows:
            if (levels and row.cefr.upper() not in levels) or not where(row):
                continue
            state = state_of(row)
            if state == "current" and not keep_current:
                continue
            turn = turns[(state, row.cefr)]
            turns[(state, row.cefr)] += 1
            keyed.append((
                (
                    _failed_recently(failed_at(row), now), _STATE_ORDER[state],
                    _CEFR_ORDER.get(row.cefr.upper(), 99), turn, place, row.step,
                ),
                int(row.id),
            ))
    return [card_id for _key, card_id in sorted(keyed)]


def card_candidates(
    session: Session,
    *,
    natives: Sequence[str] = (),
    learnings: Sequence[str] = (),
    cefr: Sequence[str] = (),
    overwrite: bool = False,
    latest_only: bool = False,
) -> list[int]:
    """Cards of each user pair's latest generation (and of older ones users are pinned to, unless
    ``latest_only``: an admin Remake, what its row shows) to make, in order: missing, then older
    (with ``overwrite``, current ones last); within a state the lower CEFR first, then the pairs
    taking turns, busiest first, then by step; cards that failed within a week last."""
    model = current_model("text")
    return _ordered(
        session, natives, learnings, cefr,
        lambda row: _state(row.card_llm_model is not None, row.card_llm_model, model),
        lambda row: row.card_failed_at, overwrite, latest_only=latest_only,
    )


def image_candidates(
    session: Session,
    *,
    natives: Sequence[str] = (),
    learnings: Sequence[str] = (),
    cefr: Sequence[str] = (),
    rerun: bool = False,
) -> list[int]:
    """Made cards (of each user pair's latest generation and of older ones users are pinned to)
    to give an image, in ``card_candidates``' order: without an image first, then (with
    ``rerun``) those whose image was made by another model than the current one; cards whose
    image failed within a week last."""
    model = current_model("image")

    def state(row) -> CardState:
        if not row.image_path:
            return "missing"
        return "current" if row.image_model == model else "older"

    return _ordered(
        session, natives, learnings, cefr, state, lambda row: row.image_failed_at, False,
        where=lambda row: row.card_llm_model is not None and (rerun or not row.image_path),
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
                TheoryCard.image_path,
            ).where(
                TheoryCard.native_language_code == native,
                TheoryCard.learning_language_code == learning,
                TheoryCard.generation == generation,
            )
        ).all()
        by_level: dict[str, dict] = {}
        for level, catalog_model, card_model, image in cards:
            row = by_level.setdefault(
                level,
                {"catalog": catalog_model, "total": 0, "current": 0, "older": 0, "missing": 0, "images": 0},
            )
            row["total"] += 1
            state = _state(card_model is not None, card_model, model)
            row[state] += 1
            row["images"] += int(card_model is not None and bool(image))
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
