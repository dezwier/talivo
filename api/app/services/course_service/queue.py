"""What the course jobs work on: the pairs that need a catalog generation, and the cards to make.

"With users" is per pair and CEFR level for the cards (``users_by_pair_level``), per pair for a
catalog (it has every level). The jobs take only what users have (``users_only``). An admin run may
go on with what no user has, in the same order with the speakers of both languages (``pair_rank``)
where users would count."""
from __future__ import annotations

from collections.abc import Callable, Sequence
from datetime import datetime, timedelta
from typing import Any, Literal, Optional

from sqlalchemy import func
from sqlmodel import Session, select

from app.llm_config.versions import card_prompt_status, prompt_status
from app.models.language import Language
from app.models.theory_card import TheoryCard
from app.models.user_theory_card import UserTheoryCard
from app.schemas.course import CourseCoverageRow
from app.services.ai_model_service import current_model
from app.services.course_service.catalog_store import (
    fits_levels,
    generation_level_counts,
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
from app.services.course_service.readings import asked_language
from app.services.language_availability_service import get_enabled_language_codes
from app.services.language_variants import pair_allowed, variant_groups

CardState = Literal["current", "older", "missing"]
_STATE_ORDER: dict[str, int] = {"missing": 0, "older": 1, "current": 2}
_CEFR_ORDER = {level: i for i, level in enumerate(("A1", "A2", "B1", "B2", "C1", "C2"))}
RECENT_FAILURE = timedelta(days=7)  # work that failed within this goes after all other work


ENTRY_LEVEL = "A1"  # where every user of a pair starts


def users_by_pair_level(session: Session) -> dict[str, dict[str, int]]:
    """Pair stem -> CEFR level -> users in that level: every user of the pair in ``ENTRY_LEVEL``,
    and in each level the users who have one of its cards in their deck (they got that far).
    "With users" is per pair and level: A2 is a level with users once someone reached it."""
    out: dict[str, dict[str, int]] = {
        stem: {ENTRY_LEVEL: count} for stem, count in user_counts_by_pair(session).items()
    }
    for native, learning, level, count in session.exec(
        select(
            TheoryCard.native_language_code, TheoryCard.learning_language_code, TheoryCard.cefr,
            func.count(func.distinct(UserTheoryCard.user_id)),
        )
        .join(UserTheoryCard, UserTheoryCard.theory_card_id == TheoryCard.id)
        .group_by(TheoryCard.native_language_code, TheoryCard.learning_language_code, TheoryCard.cefr)
    ).all():
        levels = out.setdefault(f"{native}-{learning}", {})
        key = str(level or "").upper()
        levels[key] = max(levels.get(key, 0), int(count or 0))
    return out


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
    """No generation yet, or a latest one that is not exactly 100 per level (made from scratch
    again); with ``older``, also one whose latest another model made."""
    model = catalog_model(session, pair)
    if model is None:
        return True
    latest = latest_generation(session, native=pair.native, learning=pair.learning)
    counts = generation_level_counts(session, native=pair.native, learning=pair.learning, generation=latest)
    if not fits_levels(counts):
        return True
    return older and model != current_model("text")


def course_pairs(session: Session, *, users_only: bool = True) -> list[CoursePair]:
    """The user language pairs; without ``users_only`` also the pairs that have a catalog but no
    user (an admin run with its "only pairs with users" off)."""
    groups = variant_groups(session)
    pairs = [p for p in list_user_language_pairs(session) if pair_allowed(p.native, p.learning, groups)]
    if users_only:
        return pairs
    known = set(pairs)
    for native, learning in session.exec(
        select(TheoryCard.native_language_code, TheoryCard.learning_language_code).distinct()
    ).all():
        pair = CoursePair(native=native, learning=learning)
        if pair not in known and pair_allowed(native, learning, groups):
            known.add(pair)
            pairs.append(pair)
    return pairs


def every_pair(session: Session) -> list[CoursePair]:
    """Every allowed pair of enabled languages (two different ones, not two variants of one)
    whose native language is a living one (nobody speaks an ancient or fictional language
    natively)."""
    codes = sorted(c for c in get_enabled_language_codes(session) if len(c) == 2 and c.isalpha())
    living = set(session.exec(select(Language.code).where(Language.category == "living")).all())
    groups = variant_groups(session)
    return [
        CoursePair(native=n, learning=t)
        for n in codes if n in living
        for t in codes if pair_allowed(n, t, groups)
    ]


def _latest_catalogs(
    session: Session, prompt_filter: str = "",
) -> dict[tuple[str, str], tuple[str, dict[str, int], bool]]:
    """(native, learning) -> the model that made the pair's latest generation ('' unknown), its
    cards per CEFR level, and whether any of it was not made with today's instructions; pairs
    without a generation are left out. Two queries for every pair."""
    latest = (
        select(
            TheoryCard.native_language_code.label("native"),  # type: ignore[attr-defined]
            TheoryCard.learning_language_code.label("learning"),  # type: ignore[attr-defined]
            func.max(TheoryCard.generation).label("generation"),
        )
        .group_by(TheoryCard.native_language_code, TheoryCard.learning_language_code)
        .subquery()
    )
    out: dict[tuple[str, str], tuple[str, dict[str, int], bool]] = {}
    for native, learning, level, model, version, n in session.exec(
        select(
            TheoryCard.native_language_code, TheoryCard.learning_language_code, TheoryCard.cefr,
            TheoryCard.catalog_llm_model, TheoryCard.catalog_prompt_version, func.count(),
        )
        .join(
            latest,
            (latest.c.native == TheoryCard.native_language_code)
            & (latest.c.learning == TheoryCard.learning_language_code)
            & (latest.c.generation == TheoryCard.generation),
        )
        .group_by(
            TheoryCard.native_language_code, TheoryCard.learning_language_code, TheoryCard.cefr,
            TheoryCard.catalog_llm_model, TheoryCard.catalog_prompt_version,
        )
    ).all():
        status = prompt_status(version)
        if prompt_filter and status != prompt_filter:
            continue
        known, counts, stale = out.get((native, learning), ("", {}, False))
        counts[level] = counts.get(level, 0) + int(n)
        out[(native, learning)] = (known or model or "", counts, stale or status != "current")
    return out


def catalog_pairs(
    session: Session,
    *,
    natives: Sequence[str] = (),
    learnings: Sequence[str] = (),
    older: bool = False,
    among: Sequence[CoursePair] | None = None,
    users_only: bool = True,
    model: str = "",
    prompt_filter: str = "",
    stale_prompts: bool = False,
) -> list[CoursePair]:
    """User language pairs (or ``among``; without ``users_only`` every pair of enabled languages,
    and those with a catalog) that need a generation, the pairs some user has first: within those,
    pairs without a generation first, then those whose latest is not exactly 100 per level and
    (``older``) those whose catalog another model made; within each the most users first, then the
    most speakers of both languages. The pairs no user has follow
    in the same order.
    ``model`` (the admin's model filter): ``MISSING_MODEL`` only pairs without a catalog, a model
    only pairs whose catalog it made (none for the current one). ``stale_prompts`` (the admin's
    buttons): also a catalog the current model made, when not with today's instructions. Pairs
    whose catalog failed within ``RECENT_FAILURE`` go last."""
    if among is not None:
        groups = variant_groups(session)
        pairs = [p for p in among if pair_allowed(p.native, p.learning, groups)]
    else:
        pairs = course_pairs(session, users_only=users_only)
    if among is None and not users_only:
        known = set(pairs)
        pairs += [p for p in every_pair(session) if p not in known]
    if natives:
        pairs = [p for p in pairs if p.native in natives]
    if learnings:
        pairs = [p for p in pairs if p.learning in learnings]
    ranked = rank_pairs_by_busyness(session, pairs)
    catalogs = _latest_catalogs(session, prompt_filter)
    current = current_model("text")

    def needs(p: CoursePair) -> bool:
        made = catalogs.get((p.native, p.learning))
        if prompt_filter:
            return made is not None
        if made is None:
            return True
        return not fits_levels(made[1]) or (older and made[0] != current) or (stale_prompts and made[2])

    def made_by(p: CoursePair) -> str:
        made = catalogs.get((p.native, p.learning))
        return MISSING_MODEL if made is None else (made[0] or MISSING_MODEL)

    users = user_counts_by_pair(session)
    failed = recently_failed_pairs(session, since=datetime.utcnow() - RECENT_FAILURE)
    keyed = [
        (
            ((p.native, p.learning) in failed, users.get(p.stem, 0) == 0, (p.native, p.learning) in catalogs, place),
            p,
        )
        for place, p in enumerate(ranked)
        if needs(p) and (not model or made_by(p) == model)
    ]
    return [p for _key, p in sorted(keyed, key=lambda k: k[0])]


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


def catalog_is_stale(session: Session, pair: CoursePair) -> bool:
    """The pair's latest catalog was not (all) made with today's instructions."""
    latest = latest_generation(session, native=pair.native, learning=pair.learning)
    if latest is None:
        return False
    versions = session.exec(
        select(TheoryCard.catalog_prompt_version).where(
            TheoryCard.native_language_code == pair.native,
            TheoryCard.learning_language_code == pair.learning,
            TheoryCard.generation == latest,
        ).distinct()
    ).all()
    return any(prompt_status(v) != "current" for v in versions)


def _ordered(
    session: Session,
    natives: Sequence[str],
    learnings: Sequence[str],
    cefr: Sequence[str],
    state_of: Callable[[Any], CardState],
    failed_at: Callable[[Any], Optional[datetime]],
    where: Callable[[Any], bool] = lambda row: True,
    users_only: bool = True,
    latest_only: bool = False,
) -> list[int]:
    """Cards of each pair's latest generation, and the missing ones of the older generations users
    are pinned to (a card an older generation has is never made again: the newest replaces it), in the
    levels that have users (``users_by_pair_level``; without ``users_only`` also the levels and
    pairs no user has, after all of the others), that are not current, in order (as the Cards
    tab's, ``admin_cards.priority``): the pair and level with the most users in that level first;
    then the lower CEFR level; within a level missing, then older (``state_of(row)``); within
    that the pair with the most users, then the most speakers of both languages,
    then by step. Cards whose ``failed_at(row)`` is within
    ``RECENT_FAILURE`` go after all others, in the same order. ``where`` drops rows from the list."""
    level_users = users_by_pair_level(session)
    pairs = rank_pairs_by_busyness(
        session,
        [
            p
            for p in course_pairs(session, users_only=False)
            if (not natives or p.native in natives) and (not learnings or p.learning in learnings)
            and (not users_only or level_users.get(p.stem))
        ],
    )
    levels = {c.strip().upper() for c in cefr if c and c.strip()}
    now = datetime.utcnow()
    keyed: list[tuple[tuple, int]] = []
    for place, pair in enumerate(pairs):
        in_level = level_users.get(pair.stem, {})
        generations = live_generations(session, native=pair.native, learning=pair.learning)
        if not generations:
            continue
        newest = max(generations)
        if latest_only:
            generations = [newest]
        rows = session.exec(
            select(
                TheoryCard.id, TheoryCard.step, TheoryCard.cefr, TheoryCard.card_llm_model,
                TheoryCard.card_failed_at, TheoryCard.card_prompt_version, TheoryCard.generation,
                TheoryCard.native_language_code, TheoryCard.learning_language_code,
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
            if row.generation != newest and row.card_llm_model is not None:
                continue
            level_count = in_level.get(row.cefr.upper(), 0)
            no_users = level_count == 0
            if no_users and users_only:
                continue
            state = state_of(row)
            if state == "current":
                continue
            keyed.append((
                (
                    _failed_recently(failed_at(row), now), no_users, -level_count,
                    _CEFR_ORDER.get(row.cefr.upper(), 99), _STATE_ORDER[state], place, row.step,
                ),
                int(row.id),
            ))
    return [card_id for _key, card_id in sorted(keyed)]


def _card_status(row) -> str:
    """Whether the card was made with today's instructions for its pair."""
    return card_prompt_status(
        row.card_prompt_version, asked_language(row.native_language_code, row.learning_language_code)
    )


def card_candidates(
    session: Session,
    *,
    natives: Sequence[str] = (),
    learnings: Sequence[str] = (),
    cefr: Sequence[str] = (),
    users_only: bool = True,
    model: str = "",
    prompt_filter: str = "",
    stale_prompts: bool = False,
) -> list[int]:
    """Cards of each user pair's latest generation (and the missing ones of older generations
    users are pinned to, whose made cards are never made again) to make, in order: the pair and level with the most users in that level first; then A1, then A2
    and up; within a level missing, then another model's (the current model's are never made
    again); within that the pair with the most users, then the most speakers of both
    languages, then by step; cards that failed within a week last.
    Without ``users_only`` (an admin run) also pairs no user has, after all of the user pairs' cards. ``model`` (the admin's model filter): ``MISSING_MODEL`` only missing cards, a model only
    the cards it made (none for the current one). ``stale_prompts`` (the admin's buttons): also the
    current model's cards not made with today's instructions, as another model's."""
    current = current_model("text")

    def state(row) -> CardState:
        made = _state(row.card_llm_model is not None, row.card_llm_model, current)
        if made == "current" and stale_prompts and _card_status(row) != "current":
            return "older"
        return made

    def wanted(row) -> bool:
        if prompt_filter and (not row.card_llm_model or _card_status(row) != prompt_filter):
            return False
        if not model:
            return True
        return (row.card_llm_model or MISSING_MODEL) == model

    return _ordered(
        session, natives, learnings, cefr,
        lambda row: "older" if prompt_filter else state(row),
        lambda row: row.card_failed_at, where=wanted, users_only=users_only, latest_only=bool(prompt_filter),
    )


def course_coverage(session: Session) -> list[CourseCoverageRow]:
    """Per pair and CEFR level of the pair's latest generation, the cards by state and by the model
    that made them; a user pair without a generation gets one empty row."""
    users = user_counts_by_pair(session)
    level_users = users_by_pair_level(session)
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
            select(TheoryCard.cefr, TheoryCard.catalog_llm_model, TheoryCard.card_llm_model,
                   TheoryCard.catalog_prompt_version, TheoryCard.card_prompt_version).where(
                TheoryCard.native_language_code == native,
                TheoryCard.learning_language_code == learning,
                TheoryCard.generation == generation,
            )
        ).all()
        by_level: dict[str, dict] = {}
        for level, catalog_model, card_model, catalog_ver, card_ver in cards:
            row = by_level.setdefault(
                level,
                {
                    "catalog": catalog_model, "catalog_status": prompt_status(catalog_ver),
                    "prompts": {}, "total": 0, "current": 0, "older": 0, "missing": 0, "models": {},
                },
            )
            row["total"] += 1
            row[_state(card_model is not None, card_model, model)] += 1
            if card_model is not None:
                writers = row["prompts"].setdefault(
                    card_prompt_status(card_ver, asked_language(native, learning)), {}
                )
                writers[card_model] = writers.get(card_model, 0) + 1
                row["models"][card_model] = row["models"].get(card_model, 0) + 1
        for level in sorted(by_level, key=lambda x: _CEFR_ORDER.get(x.upper(), 99)):
            r = by_level[level]
            rows.append(
                CourseCoverageRow(
                    stem=stem, native=native, learning=learning, cefr=level, generation=generation,
                    catalog_prompt_status=r["catalog_status"], card_prompt_models=r["prompts"],
                    catalog_llm_model=r["catalog"], total=r["total"], current=r["current"],
                    older=r["older"], missing=r["missing"], card_models=r["models"], users=users.get(stem, 0),
                    level_users=level_users.get(stem, {}).get(level.upper(), 0),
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
                    level_users=count, speakers=speakers.get(native, 0) + speakers.get(learning, 0),
                )
            )
    _place_rows(session, rows)
    return rows


def _place_rows(session: Session, rows: list[CourseCoverageRow]) -> None:
    """Sets each row's ``order``: where the nightly card job gets to it, by the first card of its
    pair and level in the job's list (``card_candidates`` with every pair); rows it has nothing to
    make for come after, in the same order (more users in the level, the lower level, the busier
    pair)."""
    first: dict[tuple[str, str], int] = {}
    ids = card_candidates(session, users_only=False)
    if ids:
        where = {
            int(i): (f"{n}-{t}", str(level or "").upper())
            for i, n, t, level in session.exec(
                select(
                    TheoryCard.id, TheoryCard.native_language_code, TheoryCard.learning_language_code,
                    TheoryCard.cefr,
                ).where(TheoryCard.id.in_(ids))  # type: ignore[union-attr]
            ).all()
        }
        for place, card_id in enumerate(ids):
            first.setdefault(where[card_id], place)
    pairs = {r.stem: CoursePair(native=r.native, learning=r.learning) for r in rows}
    busy = {p.stem: n for n, p in enumerate(rank_pairs_by_busyness(session, list(pairs.values())))}

    def key(r: CourseCoverageRow) -> tuple:
        level = r.cefr.upper()
        return (
            first.get((r.stem, level), len(ids)), r.level_users == 0, -r.level_users,
            _CEFR_ORDER.get(level, -1), busy.get(r.stem, 0),
        )

    for place, row in enumerate(sorted(rows, key=key)):
        row.order = place
