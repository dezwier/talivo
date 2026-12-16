"""
Make the course catalog (atomic theory-card bits) for a native-learning pair via the LLM.

Run from the api/ directory:
  python -m app.crons.jobs.course_catalog --pairs en-it
  python -m app.crons.runner --job course_catalog

One call per CEFR level, A1 to C2, each told the names of the levels before; a level that fails
its check is asked once more. A pair's generation is stored only when all six levels are in.
Without --pairs, the user pairs without a generation, busiest first (--older: also those whose
latest generation another text model made); a pair whose catalog failed in the last week goes last
(course_catalog_failure).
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
from app.crons.jobs.grammar_catalog import _language_name
from app.crons.lib import db_target_line
from app.crons.prefill_controls import PrefillRunContext
from app.crons.summary import set_run_summary
from app.services.ai_model_service import current_model
from app.services.course_service.catalog_prompt import (
    LEVEL_COUNTS,
    LEVELS,
    build_course_catalog_prompt,
    build_repair_prompt,
    level_entries,
)
from app.services.course_service.catalog_store import (
    clear_catalog_failure,
    note_catalog_failure,
    store_generation,
)
from app.services.course_service.queue import catalog_pairs, needs_generation
from app.services.grammar_catalog_service.pair import (
    GrammarPair,
    normalize_max_per_run,
    parse_grammar_pair_stem,
)
from app.services.grammar_catalog_service.yaml_io import features_from_llm_payload
from app.services.llm_service import call_llm_json

logger = logging.getLogger(__name__)

_MAX_OUTPUT_TOKENS = 16384
_DEFAULT_MAX_PER_RUN = 1


def _ask_level(prompt: str, stem: str, level: str, *, count: int, taken: set[str]) -> list:
    """One level's entries; one more try, told the problem, when the first answer fails."""
    problem = ""
    for attempt in range(2):
        text = prompt if not problem else build_repair_prompt(prompt, problem)
        data, _usage = call_llm_json(
            prompt=text,
            feature="course_catalog",
            max_output_tokens=_MAX_OUTPUT_TOKENS,
            slow=True,
            log_context=f"course_catalog:{stem}:{level}",
        )
        try:
            return level_entries(features_from_llm_payload(data), level=level, count=count, taken=taken)
        except ValueError as exc:
            problem = str(exc)
            print(f"  {level} rejected ({problem})", flush=True)
    raise ValueError(problem)


def _make_pair(session: Session, pair: GrammarPair, *, dry_run: bool) -> str:
    native_name = _language_name(session, pair.native)
    learning_name = _language_name(session, pair.learning)
    print(f"── {pair.stem} | N={native_name} T={learning_name} ──", flush=True)
    entries: list[tuple[str, str, str, str]] = []
    for level in LEVELS:
        count = LEVEL_COUNTS[level]
        prompt = build_course_catalog_prompt(
            native_name=native_name,
            learning_name=learning_name,
            level=level,
            count=count,
            earlier_names=[e[0] for e in entries],
        )
        if dry_run:
            print(f"  DRY-RUN {level} prompt_chars={len(prompt)} (no LLM call, no write)", flush=True)
            continue
        entries.extend(_ask_level(prompt, pair.stem, level, count=count, taken={e[0] for e in entries}))
        print(f"  {level} ok ({len(entries)} so far)", flush=True)
    if dry_run:
        return "dry_run"
    generation = store_generation(
        session,
        native=pair.native,
        learning=pair.learning,
        entries=entries,
        llm_model=current_model("text"),
    )
    clear_catalog_failure(session, native=pair.native, learning=pair.learning)
    session.commit()
    print(f"  OK generation {generation}: {len(entries)} cards", flush=True)
    return "made"


def _note_failure(session: Session, pair: GrammarPair) -> None:
    """Remember the failed pair (after the caller's rollback), so other pairs go first for a week."""
    try:
        note_catalog_failure(session, native=pair.native, learning=pair.learning, now=datetime.utcnow())
        session.commit()
    except Exception as exc:  # noting a failure never stops the run
        session.rollback()
        logger.warning("Could not note the failed course catalog of %s: %s", pair.stem, exc)


def _resolve(
    session: Session, *, pairs: list[str] | None, native: str | None, learning: str | None, older: bool
) -> list[GrammarPair]:
    if pairs:
        chosen = [parse_grammar_pair_stem(p) for p in pairs]
    elif native and learning:
        chosen = [GrammarPair(native=native, learning=learning)]
    else:
        return catalog_pairs(
            session,
            natives=[native] if native else (),
            learnings=[learning] if learning else (),
            older=older,
        )
    return [p for p in chosen if needs_generation(session, p, older=older)]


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
            [parse_grammar_pair_stem(p) for p in pairs]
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
                _make_pair(session, pair, dry_run=dry_run)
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
                pair = parse_grammar_pair_stem(stem)
                if not needs_generation(session, pair, older=True):
                    print(f"{stem} has a current generation. Skipped.", flush=True)
                    continue
                _make_pair(session, pair, dry_run=False)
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
