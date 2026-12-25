"""
Make the course catalog (atomic theory-card bits) for a native-learning pair via the LLM.

Run from the api/ directory:
  python -m app.crons.jobs.theory_catalog --pairs en-it
  python -m app.crons.runner --job theory_catalog

Every CEFR level, A1 to C2, is a pack of exactly 100 cards (catalog_prompt.LEVEL_COUNTS). One
call per level, told the names of the levels before; a level that comes back short is asked for the
cards it lacks ("write N more", each put where it names in the path), up to 4 calls; more than 100
are cut. A pair's generation is stored only when all six levels are in.

A pair whose latest generation is not exactly 100 per level (one made before the levels were packs
of 100) gets a new generation from scratch, like a pair without one: a catalog planned at 100 per
level makes a better path than one patched to it. An older generation the same text model made is deleted
when the new one is stored, unless a learner is on it: those keep theirs until they start the new
course themselves (new_generation.py), as with another model's.

Without --pairs, the user pairs without a generation, busiest first, then those whose latest is not
100 per level (--older: also those whose latest another text model made); after all of those, every
other pair of enabled languages with a living native language the same way (the most speakers of
the learning language first, then of the native one); a pair
whose catalog failed in the last week goes last (course_catalog_failure).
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
from app.crons.summary import RunBreakdown, set_run_summary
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
    drop_replaced_generations,
    note_catalog_failure,
    store_generation,
)
from app.services.course_service.pairs import (
    CoursePair,
    language_name,
    normalize_max_per_run,
    parse_pair_stem,
)
from app.services.course_service.queue import (
    catalog_is_stale,
    catalog_pairs,
    needs_generation,
)
from app.services.language_variants import pair_allowed, variant_groups
from app.services.llm_service import call_llm_json
from app.services.symbol_service.content import decks_for

logger = logging.getLogger(__name__)

_MAX_OUTPUT_TOKENS = 16384
_DEFAULT_MAX_PER_RUN = 1
# A level's calls: its whole answer, then "write N more" until it has exactly its size.
_MAX_CALLS_PER_LEVEL = 4

Entry = tuple[str, str, str, str, str | None]  # name, description, example, cefr, repetition


def _ask(prompt: str, stem: str, level: str) -> list[dict]:
    data, _usage = call_llm_json(
        prompt=prompt,
        feature="theory_catalog",
        max_output_tokens=_MAX_OUTPUT_TOKENS,
        slow=True,
        log_context=f"theory_catalog:{stem}:{level}",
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
    symbol_decks: list[str] | None = None,
) -> list[Entry]:
    """The level's cards in path order, exactly ``LEVEL_COUNTS[level]``: ``have`` (the cards it
    has; none for a new catalog), then one call for the whole level when it has none, and "write N
    more" calls, each new card put after the card it names, until it has them all; an answer with
    more is cut to the size. Raises ValueError when the level is still short after
    ``_MAX_CALLS_PER_LEVEL`` calls."""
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
            symbol_decks=symbol_decks,
        )
        try:
            found, skipped = level_entries(_ask(prompt, stem, level), level=level, taken=taken)
        except ValueError as exc:  # an answer of another shape
            problem = str(exc)
            print(f"  {level} answer rejected ({problem})", flush=True)
            continue
        found = found[: count - len(order)]
        order = place_after(order, [(e[0], e[4]) for e in found]) if order else [e[0] for e in found]
        for name, description, example, cefr, _after, repetition in found:
            rows[name] = (name, description, example, cefr, repetition)
            taken.add(name)
        if skipped:
            problem = f"skipped {skipped[:5]}"
        print(f"  {level} {len(order)}/{count}" + (f" ({len(skipped)} skipped)" if skipped else ""), flush=True)
    if len(order) < count:
        detail = f"; {problem}" if problem else ""
        raise ValueError(f"{level}: {len(order)} of {count} cards after {_MAX_CALLS_PER_LEVEL} calls{detail}")
    return [rows[name] for name in order]


def _make_pair(session: Session, pair: CoursePair, names: tuple[str, str], *, dry_run: bool, preserve: bool = False) -> None:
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
                symbol_decks=[deck.name for deck in decks_for(pair.learning)],
            )
        )
        print(f"  {level} ok ({len(entries)} so far)", flush=True)
    if dry_run:
        return
    model = current_model("text")
    generation = store_generation(
        session,
        native=pair.native,
        learning=pair.learning,
        entries=entries,
        llm_model=model,
    )
    dropped = [] if preserve else drop_replaced_generations(
        session, native=pair.native, learning=pair.learning, generation=generation, model=model
    )
    session.commit()
    print(f"  OK generation {generation}: {len(entries)} cards", flush=True)
    if dropped:
        print(f"  replaced generation(s) {', '.join(map(str, dropped))} of {model}: deleted", flush=True)


def _process_pair(session: Session, pair: CoursePair, *, dry_run: bool, preserve: bool = False) -> None:
    """Make the pair's next generation from scratch: every level exactly ``LEVEL_COUNTS``."""
    names = (language_name(session, pair.native), language_name(session, pair.learning))
    print(f"── {pair.stem} | N={names[0]} T={names[1]} ──", flush=True)
    _make_pair(session, pair, names, dry_run=dry_run, preserve=preserve)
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
            users_only=True,  # never a pair no user has: those only from the admin, by their row
        )
    groups = variant_groups(session)
    return [
        p for p in chosen
        if pair_allowed(p.native, p.learning, groups) and needs_generation(session, p, older=older)
    ]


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
        breakdown = RunBreakdown(current_model("text"))  # made and failed per pair, for the note in Ops
        for pair in queue:
            try:
                _process_pair(session, pair, dry_run=dry_run)
                made += 1
                breakdown.add("Catalog", f"{pair.native} → {pair.learning}", True)
            except Exception as exc:
                session.rollback()
                if not dry_run:
                    _note_failure(session, pair)
                failed += 1
                breakdown.add("Catalog", f"{pair.native} → {pair.learning}", False)
                errors.append(f"{pair.stem}: {exc}")
                print(f"ERROR {pair.stem}: {exc}", flush=True)
    print(f"Done. made={made}, skipped={failed}", flush=True)
    set_run_summary(
        f"made {made} catalogs · failed {failed}",
        breakdown.table(),
        *(f"ERROR {err}" for err in errors[:8]),
    )
    return 1 if failed else 0


def run_items_job(
    items: list[str],
    *,
    rerun: bool = False,
    stale_prompts: bool = False,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    on_item: Callable[[bool], None] | None = None,
) -> int:
    """An admin run (the Course tab's button): these pair stems, in order, each if it still needs a
    generation (none yet, one by an older model, or one not 100 per level). With ``stale_prompts``
    also one whose catalog was not made with today's instructions: a new generation next to it,
    its learners staying on theirs (as ``rerun``, a prompt refresh)."""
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
                if not pair_allowed(pair.native, pair.learning, variant_groups(session)):
                    print(f"{stem} pairs a language with itself or a variant of it. Skipped.", flush=True)
                    pair = None
                    continue
                needed = rerun or needs_generation(session, pair, older=True)
                if not needed and not (stale_prompts and catalog_is_stale(session, pair)):
                    print(f"{stem} has a current generation of {LEVEL_COUNTS[LEVELS[0]]} per level. Skipped.", flush=True)
                    continue
                _process_pair(session, pair, dry_run=False, preserve=rerun or not needed)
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
