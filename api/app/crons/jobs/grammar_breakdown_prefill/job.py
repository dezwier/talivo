"""
Make the grammar breakdowns the current text model has not made yet: (lemma, explanation
language) pairs.

The work list is the Cards tab's card generate button's under the job's params
(``prefill_scope``): lemmas whose text the current model wrote, without its breakdown in an
explanation language, for (lemma language, native language) pairs some user has, ordered by
``admin_cards.priority`` (public topics, then A1.1 before A1.2, then missing before older, then
pairs with more users, then more speakers of the lemma language). A lemma only an older model
wrote waits for its new text (the lemma prefill runs first): notes made now would not be shown
with it.

Uses the same ``get_or_create_breakdown`` path as the API (no daily quota). Work goes to the model
25 items per call, four calls at once (``grammar_breakdown_service.batch``), words with their
card's meaning; an item a batch leaves out is made one by one.

Run from the api/ directory:
  python -m app.crons.jobs.grammar_breakdown_prefill
  python -m app.crons.runner --job grammar_breakdown_prefill

Options (CLI):
  --max-items N   Stop after N successful generations (default 100)
  --languages     Only these lemma languages (e.g. nl fr)
  --topics        Only lemmas on these topics (id, exact name, or regex)
  --dry-run       Print the ordered work list without calling the LLM

On exit or KeyboardInterrupt, prints a token/cost report (implicit cache tokens and USD).

The admin's Cards tab hands its own work list (``items``: the first ``max_items`` of the same list
under its filters), optionally with ``rerun``: the current model's breakdown of an item is made
again and replaces the stored one.
"""

from __future__ import annotations

import logging
import sys
from collections import Counter
from collections.abc import Callable
from typing import Any

from sqlalchemy import delete, func, select, tuple_
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import db_target_line
from app.crons.prefill_controls import PrefillRunContext
from app.crons.prefill_scope import scheduled_items
from app.crons.summary import made_summary, set_run_summary
from app.models.grammar_breakdown import GrammarBreakdown
from app.services.ai_model_service import current_model
from app.services.lemma_service.generation_usage import (
    LemmaGenerationRunStats,
    print_lemma_generation_run_report,
)

# isort: split
# After lemma_service: the breakdown package and lemma_service import each other.
from app.services.grammar_breakdown_service.batch import (
    BATCH_SIZE,
    PARALLEL_CALLS,
    generate_breakdowns_batched,
)
from app.services.grammar_breakdown_service.service import get_or_create_breakdown

from .llm_prompts import phrase_for_log

logger = logging.getLogger(__name__)


def _with_breakdown(session: Session, rows: list[tuple[int, str, str]]) -> set[tuple[int, str]]:
    """The (lemma, native) pairs among ``rows`` that already have a breakdown (an older model's):
    what the run's note counts as "newer model" rather than "new"."""
    if not rows:
        return set()
    keys = [(lemma_id, native) for lemma_id, _target, native in rows]
    found = session.exec(
        select(GrammarBreakdown.lemma_id, func.lower(GrammarBreakdown.explanation_language_code))
        .where(tuple_(GrammarBreakdown.lemma_id, func.lower(GrammarBreakdown.explanation_language_code)).in_(keys))
    ).all()
    session.rollback()
    return {(int(lemma_id), str(native)) for lemma_id, native in found}


def _print_pairs(title: str, rows: list[tuple[int, str, str]]) -> None:
    counts = Counter((target, native) for _lemma_id, target, native in rows)
    if not counts:
        print(f"{title} (none)", flush=True)
        return
    print(title, flush=True)
    for (target, native), n in sorted(counts.items(), key=lambda x: (-x[1], x[0])):
        print(f"  {target} -> {native}: {n}", flush=True)


def run(
    session: Session,
    *,
    max_items: int,
    items: list[tuple[int, str, str]],
    dry_run: bool = False,
    cost_stats: LemmaGenerationRunStats | None = None,
    run_context: PrefillRunContext | None = None,
    rerun: bool = False,
    label: str = "admin list",
) -> dict[str, Any]:
    """Make the breakdowns of ``items`` in order, until ``max_items`` succeeded. Returns stats."""
    ctx = run_context or PrefillRunContext()
    ranked = [(int(lid), str(lang).lower(), str(native).lower()) for lid, lang, native in items]
    print("=== grammar_breakdown_prefill: start overview ===", flush=True)
    print(db_target_line(settings.database_url), flush=True)
    print(
        f"Candidates: {len(ranked)} lemma+native pair(s) ({label}"
        + (", rerun: each replaces the current model's breakdown)" if rerun else ")"),
        flush=True,
    )
    _print_pairs("Per pair — lemma language -> explanation language:", ranked)
    print(
        f"Will process up to {max_items} {'(dry-run listings)' if dry_run else 'successful breakdowns'} "
        f"| dry_run={dry_run}",
        flush=True,
    )
    print("=== grammar_breakdown_prefill: begin items ===", flush=True)
    return _process(session, ranked, max_items=max_items, dry_run=dry_run, cost_stats=cost_stats,
                    ctx=ctx, rerun=rerun, stats={"candidates": len(ranked)})


def _process(
    session: Session,
    ranked: list[tuple[int, str, str]],
    *,
    max_items: int,
    dry_run: bool,
    cost_stats: LemmaGenerationRunStats | None,
    ctx: PrefillRunContext,
    rerun: bool,
    stats: dict[str, Any],
) -> dict[str, Any]:
    """Make the breakdowns of ``ranked`` in order, until ``max_items`` succeeded."""
    stats.update({"processed": 0, "filled": 0, "errors": 0, "skipped": 0, "dry_run_list_len": 0})
    older = _with_breakdown(session, ranked[: max_items * 2]) if not dry_run else set()

    # Work waits here and goes to the model BATCH_SIZE at a time (grammar_breakdown_service.batch);
    # what a batch leaves out is made one by one.
    pending: list[tuple[int, str, str, str, str]] = []
    # (lemma language -> explanation language, "new" or "newer model") -> notes made, for Ops.
    made: Counter[tuple[str, str]] = stats.setdefault("made", Counter())

    def _flush() -> None:
        if not pending:
            return
        rows = list(pending)
        pending.clear()
        try:
            done, usage = generate_breakdowns_batched([(r[0], r[2]) for r in rows], overwrite=rerun)
        except Exception as e:
            logger.warning("grammar_breakdown_prefill batch failed: %s", e)
            done, usage = set(), None
        if cost_stats is not None and usage:
            cost_stats.add_usage(usage, calls=int(usage.get("llm_calls") or 1))
        for lemma_id, target, native, phrase, kind in rows:
            ok = (lemma_id, native) in done or (not ctx.cancelled() and _generate_one(lemma_id, native, phrase))
            ctx.item_done(ok)
            if ok:
                stats["filled"] += 1
                made[(f"{target} → {native}", kind)] += 1
                if cost_stats is not None:
                    cost_stats.lemmas_generated += 1
                print(
                    f'"{phrase}" -> {target} | explain={native} | OK',
                    flush=True,
                )
            else:
                stats["errors"] += 1

    def _generate_one(lemma_id: int, native: str, phrase: str) -> bool:
        try:
            token_usage: dict[str, Any] = {}
            if rerun:  # the stored one goes; a failure below rolls this back
                session.exec(delete(GrammarBreakdown).where(
                    GrammarBreakdown.lemma_id == lemma_id,
                    func.lower(GrammarBreakdown.explanation_language_code) == native,
                    GrammarBreakdown.model == current_model("text"),
                ))
            get_or_create_breakdown(
                session=session,
                lemma_id=lemma_id,
                explanation_language_code=native,
                captured_usage=token_usage,
                order=[current_model("text")],
            )
            session.commit()
            if cost_stats is not None and token_usage:
                cost_stats.add_usage(token_usage, calls=int(token_usage.get("llm_calls") or 1))
            return True
        except Exception as e:
            session.rollback()
            logger.warning(
                "grammar_breakdown_prefill failed phrase=%r lemma_id=%s native=%s: %s",
                phrase, lemma_id, native, e,
            )
            print(
                f'"{phrase}" -> explain={native} | ERROR: {type(e).__name__}: {e}',
                file=sys.stderr,
                flush=True,
            )
            return False

    for lemma_id, target, native in ranked:
        if ctx.cancelled():
            stats["cancelled"] = True
            print("Cancelled by request.", flush=True)
            break
        if stats["filled"] + len(pending) >= max_items and not dry_run:
            break
        if dry_run and stats["dry_run_list_len"] >= max_items:
            break

        stats["processed"] += 1
        phrase = phrase_for_log(session, lemma_id)

        if dry_run:
            print(
                f'[dry-run] "{phrase}" -> {target} | explain={native}',
                flush=True,
            )
            logger.info(
                "grammar_breakdown_prefill dry-run: phrase=%r lemma_id=%s target=%s native=%s",
                phrase,
                lemma_id,
                target,
                native,
            )
            stats["dry_run_list_len"] += 1
            continue

        pending.append((lemma_id, target, native, phrase, "newer model" if (lemma_id, native) in older else "new"))
        if len(pending) >= BATCH_SIZE * PARALLEL_CALLS:
            _flush()

    if not ctx.cancelled():
        _flush()

    return stats


def run_prefill_job(
    *,
    max_items: int = 100,
    languages: list[str] | None = None,
    topics: list[str | int] | None = None,
    dry_run: bool = False,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    on_item: Callable[[bool], None] | None = None,
    items: list[tuple[int, str, str]] | None = None,
    rerun: bool = False,
) -> int:
    if languages is not None and len(languages) == 0:
        print("ERROR: languages list must be non-empty when provided", file=sys.stderr)
        return 1
    if topics is not None and len(topics) == 0:
        print("ERROR: topics list must be non-empty when provided", file=sys.stderr)
        return 1
    label = "admin list"
    if items is None:
        label = "scheduled"
        try:
            items = scheduled_items("breakdown", topics=topics, languages=languages)
        except ValueError as e:
            print(f"ERROR: {e}", file=sys.stderr)
            return 1
        except Exception:
            logger.exception("grammar_breakdown_prefill could not list its work")
            return 1

    # Keep cron output clean: terminal prints concise progress lines; logs only warn/error.
    logging.basicConfig(level=logging.WARNING, format="%(levelname)s %(message)s")
    for noisy_logger in (
        "app.services.grammar_breakdown_service.service",
        "app.services.grammar_breakdown_service.card_prefill",
    ):
        logging.getLogger(noisy_logger).setLevel(logging.ERROR)
    cost_stats = LemmaGenerationRunStats()
    run_context = PrefillRunContext(should_cancel=should_cancel, log_line=log_line, on_item=on_item)
    exit_code = 0
    try:
        with Session(engine) as session:
            stats = run(
                session,
                max_items=max_items,
                items=items,
                dry_run=dry_run,
                cost_stats=cost_stats if not dry_run else None,
                run_context=run_context,
                rerun=rerun,
                label=label,
            )
        print("=== grammar_breakdown_prefill: end overview ===", flush=True)
        print(
            f"Candidates={stats.get('candidates', 0)} | Processed={stats.get('processed', 0)} | "
            f"Done={stats['filled']} | Failed={stats['errors']} | "
            f"DryRunLines={stats.get('dry_run_list_len', 0)}",
            flush=True,
        )
        if not dry_run:
            set_run_summary(
                f"made {stats['filled']} breakdowns · failed {stats['errors']}",
                made_summary(stats.get("made") or {}),
            )
        logger.info(
            "grammar_breakdown_prefill done: candidates=%s processed=%s filled=%s errors=%s dry_run_lines=%s",
            stats.get("candidates", 0),
            stats.get("processed", 0),
            stats["filled"],
            stats["errors"],
            stats.get("dry_run_list_len", 0),
        )
    except KeyboardInterrupt:
        cost_stats.interrupted = True
        logger.warning("Interrupted by user (KeyboardInterrupt)")
        exit_code = 130
    except Exception:
        logger.exception("grammar_breakdown_prefill job failed")
        exit_code = 1
    finally:
        if not dry_run:
            print_lemma_generation_run_report(
                cost_stats,
                title="grammar_breakdown_prefill",
            )
    return exit_code
