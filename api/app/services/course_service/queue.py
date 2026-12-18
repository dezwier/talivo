"""What the course jobs work on: the pairs that need a catalog generation."""
from __future__ import annotations

from collections.abc import Callable, Sequence
from datetime import datetime, timedelta
from typing import Any, Literal, Optional

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.language import Language
from app.models.theory_card import TheoryCard
from app.schemas.course import CourseCoverageRow
from app.services.ai_model_service import current_model
from app.services.course_service.catalog_store import (
    generations_to_fit,
    latest_generation,
    live_generations,
    recently_failed_pairs,
)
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


# The admin's model filter value for what no model made yet (a pair without a catalog, a card
# without content); as the Cards tab's (admin_cards.filters.MISSING).
MISSING_MODEL = "missing"


def catalog_model(session: Session, pair: CoursePair) -> str | None:
    """The model that made the pair's latest catalog; None when it has none."""
    latest = latest_generation(session, native=pair.native, learning=pair.learning)
    if latest is None:
        return None
    return session.exec(
        select(TheoryCard.catalog_llm_model).where(
            TheoryCard.native_language_code == pair.native,
            TheoryCard.learning_language_code == pair.learning,
            TheoryCard.generation == latest,
        )
    ).first() or ""


def needs_generation(session: Session, pair: CoursePair, *, older: bool = False) -> bool:
    """No generation yet; with ``older``, also one whose latest was not made by the current model."""
    model = catalog_model(session, pair)
    if model is None:
        return True
    return older and model != current_model("text")


def needs_fit(session: Session, pair: CoursePair) -> bool:
    """A live generation (the latest, or one a user is pinned to) whose levels are not exactly
    their size (``catalog_prompt.LEVEL_COUNTS``)."""
    return bool(generations_to_fit(session, native=pair.native, learning=pair.learning))


def needs_catalog_work(session: Session, pair: CoursePair, *, older: bool = False) -> bool:
    """A generation to make (``needs_generation``) or one to fit (``needs_fit``)."""
    return needs_generation(session, pair, older=older) or needs_fit(session, pair)


def course_pairs(session: Session, *, users_only: bool = True) -> list[CoursePair]:
    """The user language pairs; without ``users_only`` also the pairs that have a catalog but no
    user (an admin run with its "only pairs with users" off)."""
    pairs = list_user_language_pairs(session)
    if users_only:
        return pairs
    known = set(pairs)
    for native, learning in session.exec(
        select(TheoryCard.native_language_code, TheoryCard.learning_language_code).distinct()
    ).all():
        pair = CoursePair(native=native, learning=learning)
        if pair not in known:
            known.add(pair)
            pairs.append(pair)
    return pairs


def catalog_pairs(
    session: Session,
    *,
    natives: Sequence[str] = (),
    learnings: Sequence[str] = (),
    older: bool = False,
    among: Sequence[CoursePair] | None = None,
    users_only: bool = True,
    model: str = "",
) -> list[CoursePair]:
    """User language pairs (or ``among``; without ``users_only`` also those with a catalog and no
    user) that need catalog work: those without a generation first, then (``older``) those whose
    catalog another model made and those with a live generation whose levels are not exactly 100; within each the most users first, then the most speakers of both languages.
    ``model`` (the admin's model filter): ``MISSING_MODEL`` only pairs without a catalog, a model
    only pairs whose catalog it made (none for the current one). Pairs whose catalog failed within
    ``RECENT_FAILURE`` go last."""
    pairs = list(among) if among is not None else course_pairs(session, users_only=users_only)
    if natives:
        pairs = [p for p in pairs if p.native in natives]
    if learnings:
        pairs = [p for p in pairs if p.learning in learnings]
    ranked = rank_pairs_by_busyness(session, pairs)
    wanted = [
        p for p in ranked
        if needs_catalog_work(session, p, older=older)
        and (not model or (catalog_model(session, p) or MISSING_MODEL) == model)
    ]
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


def _ordered(
    session: Session,
    natives: Sequence[str],
    learnings: Sequence[str],
    cefr: Sequence[str],
    state_of: Callable[[Any], CardState],
    failed_at: Callable[[Any], Optional[datetime]],
    where: Callable[[Any], bool] = lambda row: True,
    users_only: bool = True,
) -> list[int]:
    """Cards of each user pair's latest generation and of the older ones users are pinned to
    (without ``users_only`` also of pairs no user has) that are not current, in order: the lower
    CEFR level first (as the Cards tab's packs); within a level missing, then older
    (``state_of(row)``); within that the pair with the most users first, then the most speakers of
    both languages, then by step. Cards whose ``failed_at(row)`` is within ``RECENT_FAILURE`` go
    after all others, in the same order. ``where`` drops rows from the list."""
    pairs = rank_pairs_by_busyness(
        session,
        [
            p
            for p in course_pairs(session, users_only=users_only)
            if (not natives or p.native in natives) and (not learnings or p.learning in learnings)
        ],
    )
    levels = {c.strip().upper() for c in cefr if c and c.strip()}
    now = datetime.utcnow()
    keyed: list[tuple[tuple, int]] = []
    for place, pair in enumerate(pairs):
        generations = live_generations(session, native=pair.native, learning=pair.learning)
        if not generations:
            continue
        rows = session.exec(
            select(
                TheoryCard.id, TheoryCard.step, TheoryCard.cefr, TheoryCard.card_llm_model,
                TheoryCard.card_failed_at,
            )
            .where(
                TheoryCard.native_language_code == pair.native,
                TheoryCard.learning_language_code == pair.learning,
                TheoryCard.generation.in_(generations),  # type: ignore[attr-defined]
            )
            .order_by(TheoryCard.step, TheoryCard.generation)
        ).all()
        for row in rows:
            if (levels and row.cefr.upper() not in levels) or not where(row):
                continue
            state = state_of(row)
            if state == "current":
                continue
            keyed.append((
                (
                    _failed_recently(failed_at(row), now), _CEFR_ORDER.get(row.cefr.upper(), 99),
                    _STATE_ORDER[state], place, row.step,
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
    users_only: bool = True,
    model: str = "",
) -> list[int]:
    """Cards of each user pair's latest generation (and of older ones users are pinned to) to
    make, in order: A1 first, then A2 and up; within a level missing, then another model's (the
    current model's are never made again); within that the pair with the most users first, then
    the most speakers of both languages, then by step; cards that failed within a week last. Without ``users_only`` also pairs no user
    has. ``model`` (the admin's model filter): ``MISSING_MODEL`` only missing cards, a model only
    the cards it made (none for the current one)."""
    current = current_model("text")

    def wanted(row) -> bool:
        if not model:
            return True
        return (row.card_llm_model or MISSING_MODEL) == model

    return _ordered(
        session, natives, learnings, cefr,
        lambda row: _state(row.card_llm_model is not None, row.card_llm_model, current),
        lambda row: row.card_failed_at, where=wanted, users_only=users_only,
    )


def course_coverage(session: Session) -> list[CourseCoverageRow]:
    """Per pair and CEFR level of the pair's latest generation, the cards by state and by the model
    that made them; a user pair without a generation gets one empty row."""
    users = user_counts_by_pair(session)
    model = current_model("text")
    speakers = {
        code: int(n or 0) for code, n in session.exec(select(Language.code, Language.speakers)).all()
    }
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
            select(TheoryCard.cefr, TheoryCard.catalog_llm_model, TheoryCard.card_llm_model).where(
                TheoryCard.native_language_code == native,
                TheoryCard.learning_language_code == learning,
                TheoryCard.generation == generation,
            )
        ).all()
        by_level: dict[str, dict] = {}
        for level, catalog_model, card_model in cards:
            row = by_level.setdefault(
                level,
                {"catalog": catalog_model, "total": 0, "current": 0, "older": 0, "missing": 0, "models": {}},
            )
            row["total"] += 1
            row[_state(card_model is not None, card_model, model)] += 1
            if card_model is not None:
                row["models"][card_model] = row["models"].get(card_model, 0) + 1
        for level in sorted(by_level, key=lambda x: _CEFR_ORDER.get(x.upper(), 99)):
            r = by_level[level]
            rows.append(
                CourseCoverageRow(
                    stem=stem, native=native, learning=learning, cefr=level, generation=generation,
                    catalog_llm_model=r["catalog"], total=r["total"], current=r["current"],
                    older=r["older"], missing=r["missing"], card_models=r["models"], users=users.get(stem, 0),
                    speakers=speakers.get(native, 0) + speakers.get(learning, 0),
                )
            )
    for stem, count in sorted(users.items()):
        native, learning = stem.split("-", 1)
        if (native, learning) not in latest:
            rows.append(
                CourseCoverageRow(
                    stem=stem, native=native, learning=learning, cefr="", generation=0,
                    catalog_llm_model="", total=0, current=0, older=0, missing=0, users=count,
                    speakers=speakers.get(native, 0) + speakers.get(learning, 0),
                )
            )
    return rows
