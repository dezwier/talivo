"""
Make the course catalog (atomic theory-card bits) for a native-learning pair via the LLM.

Run from the api/ directory:
  python -m app.crons.jobs.course_catalog --pairs en-it
  python -m app.crons.runner --job course_catalog

Every CEFR level, A1 to C2, is a pack of exactly 100 cards (catalog_prompt.LEVEL_COUNTS). One
call per level, told the names of the levels before; a level that comes back short is asked for the
cards it lacks ("write N more", each put where it names in the path), up to 4 calls; more than 100
are cut. A pair's generation is stored only when all six levels are in.

A live generation (the latest, or one a user is pinned to) that is not exactly 100 per level, such
as one made before the levels were packs of 100, is fitted in place: a level over 100 hands its
last cards to the next level, a level under 100 gets the cards it lacks. Made cards and learners'
progress stay.

Without --pairs, the user pairs without a generation, busiest first (--older: also those whose
latest generation another text model made), and those with a generation to fit; a pair whose
catalog failed in the last week goes last (course_catalog_failure).
"""
from __future__ import annotations

import argparse
import logging
import sys
from collections.abc import Callable
from datetime import datetime

from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import db_target_line
from app.crons.prefill_controls import PrefillRunContext
from app.crons.summary import set_run_summary
from app.models.theory_card import TheoryCard
from app.services.ai_model_service import current_model
from app.services.course_service.catalog_prompt import (
    LEVEL_COUNTS,
    LEVELS,
    build_course_catalog_prompt,
    features_from_llm_payload,
    level_entries,
    place_after,
)
from app.services.course_service.catalog_store import (
    clear_catalog_failure,
    generation_cards,
    generations_to_fit,
    note_catalog_failure,
    store_generation,
)
from app.services.course_service.pairs import (
    CoursePair,
    language_name,
    normalize_max_per_run,
    parse_pair_stem,
)
from app.services.course_service.queue import catalog_pairs, needs_catalog_work, needs_generation
from app.services.llm_service import call_llm_json

logger = logging.getLogger(__name__)

_MAX_OUTPUT_TOKENS = 16384
_DEFAULT_MAX_PER_RUN = 1
# A level's calls: its whole answer, then "write N more" until it has exactly its size.
_MAX_CALLS_PER_LEVEL = 4

Entry = tuple[str, str, str, str]  # name, description, example, cefr


def _ask(prompt: str, stem: str, level: str) -> list[dict]:
    data, _usage = call_llm_json(
        prompt=prompt,
        feature="course_catalog",
        max_output_tokens=_MAX_OUTPUT_TOKENS,
        slow=True,
        log_context=f"course_catalog:{stem}:{level}",
    )
    return features_from_llm_payload(data)


def _fill_level(
    *,
    stem: str,
    native_name: str,
    learning_name: str,
    level: str,
    earlier: list[str],
    have: list[Entry],
    taken: set[str],
    later: list[str] | None = None,
) -> list[Entry]:
    """The level's cards in path order, exactly ``LEVEL_COUNTS[level]``: ``have`` (the cards it
    has; none for a new catalog), then one call for the whole level when it has none, and "write N
    more" calls, each new card put after the card it names, until it has them all; an answer with
    more is cut to the size. Raises ValueError when the level is still short after
    ``_MAX_CALLS_PER_LEVEL`` calls. ``later``: the cards of the levels after it (a fit has them),
    shown so the model does not offer them again."""
    count = LEVEL_COUNTS[level]
    rows: dict[str, Entry] = {e[0]: e for e in have}
    order = [e[0] for e in have]
    taken = set(taken) | set(order)
    problem = ""
    for _call in range(_MAX_CALLS_PER_LEVEL):
        if len(order) >= count:
            break
        prompt = build_course_catalog_prompt(
            native_name=native_name,
            learning_name=learning_name,
            level=level,
            count=count,
            earlier_names=earlier,
            level_names=order or None,
            later_names=later,
        )
        try:
            found, skipped = level_entries(_ask(prompt, stem, level), level=level, taken=taken)
        except ValueError as exc:  # an answer of another shape
            problem = str(exc)
            print(f"  {level} answer rejected ({problem})", flush=True)
            continue
        found = found[: count - len(order)]
        order = place_after(order, [(e[0], e[4]) for e in found]) if order else [e[0] for e in found]
        for name, description, example, cefr, _after in found:
            rows[name] = (name, description, example, cefr)
            taken.add(name)
        if skipped:
            problem = f"skipped {skipped[:5]}"
        print(f"  {level} {len(order)}/{count}" + (f" ({len(skipped)} skipped)" if skipped else ""), flush=True)
    if len(order) < count:
        detail = f"; {problem}" if problem else ""
        raise ValueError(f"{level}: {len(order)} of {count} cards after {_MAX_CALLS_PER_LEVEL} calls{detail}")
    return [rows[name] for name in order]


def _make_pair(session: Session, pair: CoursePair, names: tuple[str, str], *, dry_run: bool) -> None:
    """A new generation of the pair: every level exactly its size."""
    native_name, learning_name = names
    entries: list[Entry] = []
    for level in LEVELS:
        if dry_run:
            prompt = build_course_catalog_prompt(
                native_name=native_name, learning_name=learning_name, level=level,
                count=LEVEL_COUNTS[level], earlier_names=[],
            )
            print(f"  DRY-RUN {level} prompt_chars={len(prompt)} (no LLM call, no write)", flush=True)
            continue
        entries.extend(
            _fill_level(
                stem=pair.stem, native_name=native_name, learning_name=learning_name, level=level,
                earlier=[e[0] for e in entries], have=[], taken={e[0] for e in entries},
            )
        )
        print(f"  {level} ok ({len(entries)} so far)", flush=True)
    if dry_run:
        return
    generation = store_generation(
        session,
        native=pair.native,
        learning=pair.learning,
        entries=entries,
        llm_model=current_model("text"),
    )
    session.commit()
    print(f"  OK generation {generation}: {len(entries)} cards", flush=True)


def _fit_generation(
    session: Session, pair: CoursePair, generation: int, names: tuple[str, str], *, dry_run: bool
) -> None:
    """Bring one generation to exactly ``LEVEL_COUNTS`` per level, in place: a level over its size
    hands its last cards (its hardest) to the next level, as that level's first; a level under it
    gets the cards it lacks from the model, each put where it names in the path. Cards keep their
    id, content and every learner's progress; the steps are numbered again. Added cards carry the
    generation's catalog model, so it stays one catalog. C2 over its size is left to a person."""
    native_name, learning_name = names
    cards = generation_cards(session, native=pair.native, learning=pair.learning, generation=generation)
    stray = sorted({c.cefr for c in cards if c.cefr.upper() not in LEVEL_COUNTS})
    if stray:
        raise ValueError(f"generation {generation}: cards outside {LEVELS[0]}-{LEVELS[-1]} ({', '.join(stray)})")
    by_level: dict[str, list[TheoryCard]] = {level: [] for level in LEVELS}
    for card in cards:
        by_level[card.cefr.upper()].append(card)
    print(
        f"  fit generation {generation}: "
        + ", ".join(f"{level} {len(by_level[level])}" for level in LEVELS),
        flush=True,
    )
    model = cards[0].catalog_llm_model if cards else current_model("text")
    taken = {c.name for c in cards}
    ordered: list[TheoryCard] = []
    carry: list[TheoryCard] = []
    for level in LEVELS:
        count = LEVEL_COUNTS[level]
        level_cards = carry + by_level[level]
        level_cards, carry = level_cards[:count], level_cards[count:]
        if carry and level == LEVELS[-1]:
            raise ValueError(
                f"generation {generation}: {level} has {count + len(carry)} cards; take {len(carry)} out by hand"
            )
        if carry:
            print(f"  {level} over by {len(carry)}: they open {LEVELS[LEVELS.index(level) + 1]}", flush=True)
        if dry_run:
            if len(level_cards) < count:
                print(f"  DRY-RUN {level}: would add {count - len(level_cards)} (no LLM call, no write)", flush=True)
            ordered.extend(level_cards)
            continue
        for card in level_cards:
            card.cefr = level
        if len(level_cards) < count:
            known = {c.name for c in ordered} | {c.name for c in level_cards}
            filled = _fill_level(
                stem=pair.stem, native_name=native_name, learning_name=learning_name, level=level,
                earlier=[c.name for c in ordered],
                have=[(c.name, c.scope, c.example, level) for c in level_cards],
                taken=taken,
                later=[c.name for c in cards if c.name not in known],
            )
            by_name = {c.name: c for c in level_cards}
            for name, description, example, cefr in filled:
                card = by_name.get(name)
                if card is None:
                    card = TheoryCard(
                        native_language_code=pair.native, learning_language_code=pair.learning,
                        generation=generation, step=0, name=name, cefr=cefr, scope=description,
                        example=example, catalog_llm_model=model,
                    )
                    session.add(card)
                    taken.add(name)
                ordered.append(card)
        else:
            ordered.extend(level_cards)
    if dry_run:
        return
    for step, card in enumerate(ordered, start=1):
        card.step = step
        session.add(card)
    session.commit()
    print(f"  OK generation {generation}: {len(ordered)} cards, {LEVEL_COUNTS[LEVELS[0]]} per level", flush=True)


def _process_pair(session: Session, pair: CoursePair, *, older: bool, dry_run: bool) -> None:
    """Make the pair's next generation when it needs one, then fit every live generation that is
    not exactly ``LEVEL_COUNTS`` per level."""
    names = (language_name(session, pair.native), language_name(session, pair.learning))
    print(f"── {pair.stem} | N={names[0]} T={names[1]} ──", flush=True)
    if needs_generation(session, pair, older=older):
        _make_pair(session, pair, names, dry_run=dry_run)
    for generation in generations_to_fit(session, native=pair.native, learning=pair.learning):
        _fit_generation(session, pair, generation, names, dry_run=dry_run)
    if not dry_run:
        clear_catalog_failure(session, native=pair.native, learning=pair.learning)
        session.commit()


def _note_failure(session: Session, pair: CoursePair) -> None:
    """Remember the failed pair (after the caller's rollback), so other pairs go first for a week."""
    try:
        note_catalog_failure(session, native=pair.native, learning=pair.learning, now=datetime.utcnow())
        session.commit()
    except Exception as exc:  # noting a failure never stops the run
        session.rollback()
        logger.warning("Could not note the failed course catalog of %s: %s", pair.stem, exc)


def _resolve(
    session: Session, *, pairs: list[str] | None, native: str | None, learning: str | None, older: bool
) -> list[CoursePair]:
    if pairs:
        chosen = [parse_pair_stem(p) for p in pairs]
    elif native and learning:
        chosen = [CoursePair(native=native, learning=learning)]
    else:
        return catalog_pairs(
            session,
            natives=[native] if native else (),
            learnings=[learning] if learning else (),
            older=older,
        )
    return [p for p in chosen if needs_catalog_work(session, p, older=older)]


def run_catalog_job(
    *,
    pairs: list[str] | None = None,
    native: str | None = None,
    learning: str | None = None,
    max_pairs: int | None = _DEFAULT_MAX_PER_RUN,
    older: bool = False,
    dry_run: bool = False,
) -> int:
    try:
        if pairs:
            [parse_pair_stem(p) for p in pairs]
    except ValueError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    native = native.strip().lower() if native else None
    learning = learning.strip().lower() if learning else None
    limit = normalize_max_per_run(max_pairs, default=_DEFAULT_MAX_PER_RUN)
    print(db_target_line(settings.database_url), flush=True)
    made = failed = 0
    errors: list[str] = []
    with Session(engine) as session:
        queue = _resolve(session, pairs=pairs, native=native, learning=learning, older=older)
        if limit is not None:
            queue = queue[:limit]
        if not queue:
            print("No pair needs a course catalog. Nothing to do.", flush=True)
            set_run_summary("0 catalogs to make")
            return 0
        print(f"Pairs: {', '.join(p.stem for p in queue)}", flush=True)
        for pair in queue:
            try:
                _process_pair(session, pair, older=older, dry_run=dry_run)
                made += 1
            except Exception as exc:
                session.rollback()
                if not dry_run:
                    _note_failure(session, pair)
                failed += 1
                errors.append(f"{pair.stem}: {exc}")
                print(f"ERROR {pair.stem}: {exc}", flush=True)
    print(f"Done. made={made}, skipped={failed}", flush=True)
    set_run_summary(
        f"Pairs: {', '.join(p.stem for p in queue)}",
        f"made={made}, skipped={failed}",
        *(f"ERROR {err}" for err in errors[:8]),
    )
    return 1 if failed else 0


def run_items_job(
    items: list[str],
    *,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    on_item: Callable[[bool], None] | None = None,
) -> int:
    """An admin run (the Course tab's button): these pair stems, in order, each if it still needs a
    generation (none yet, or one by an older model)."""
    ctx = PrefillRunContext(should_cancel=should_cancel, log_line=log_line, on_item=on_item)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    failed = 0
    with Session(engine) as session:
        for stem in items:
            if ctx.cancelled():
                print("Cancelled.", flush=True)
                break
            pair = None
            try:
                pair = parse_pair_stem(stem)
                if not needs_catalog_work(session, pair, older=True):
                    print(f"{stem} has a current generation of {LEVEL_COUNTS[LEVELS[0]]} per level. Skipped.", flush=True)
                    continue
                _process_pair(session, pair, older=True, dry_run=False)
            except Exception as exc:
                session.rollback()
                if pair is not None:
                    _note_failure(session, pair)
                failed += 1
                ctx.item_done(False)
                print(f"ERROR {stem}: {exc}", flush=True)
                continue
            ctx.item_done(True)
    return 1 if failed else 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Make the course catalog for a language pair")
    parser.add_argument("--pairs", nargs="*", default=None, metavar="NATIVE-LEARNING")
    parser.add_argument("--native", default=None, metavar="CODE")
    parser.add_argument("--learning", default=None, metavar="CODE")
    parser.add_argument("--older", action="store_true", help="Also pairs whose latest generation another model made.")
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--max", "--max-pairs", dest="max_pairs", type=int, default=_DEFAULT_MAX_PER_RUN)
    args = parser.parse_args()
    if args.pairs is not None and not args.pairs:
        print("ERROR: --pairs requires at least one stem (e.g. --pairs en-it)", file=sys.stderr)
        return 1
    return run_catalog_job(
        pairs=args.pairs,
        native=args.native,
        learning=args.learning,
        max_pairs=args.max_pairs,
        older=args.older,
        dry_run=args.dry_run,
    )


if __name__ == "__main__":
    raise SystemExit(main())
