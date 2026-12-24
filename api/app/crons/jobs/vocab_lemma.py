"""
Make the lemmas the current text model has not made yet: (concept_id, language) pairs.

The work list is the Cards tab's lemma generate button's under the job's params
(``prefill_scope``): pairs without a lemma, or with an AI lemma without a version of the current
text model, in languages some user speaks or learns, ordered by ``admin_cards.priority`` (public
topics, then A1.1 before A1.2, then missing before older, then languages with more users, then
more speakers). An older lemma gets the version only: its rows, id, user progress and audio stay,
older versions stay as the fallback. So a new model needs no separate rerun. A lemma typed by hand
is never redone.

Run from the api/ directory:
  python -m app.crons.jobs.vocab_lemma
  python -m app.crons.jobs.vocab_lemma --topics 12 34
  python -m app.crons.jobs.vocab_lemma --topics "A1 Vocab" "B2 Vocab"
  python -m app.crons.jobs.vocab_lemma --topics "A1 Vocab.*"
  python -m app.crons.runner --job vocab_lemma

On exit or KeyboardInterrupt, prints a token/cost report including implicit cache
(cached_content_token_count) and estimated USD cost (lfd-llm OpenAI rates).

Cards go to the model 25 at a time per language, four calls at once
(``generation_batch``); cards a batch leaves out or gets wrong go again in small groups, then on
their own.
The static rules lead every prompt, so batches of one language share the cached prefix.

The admin's Cards tab hands its own work list (``items``: the first ``max_items`` of the same
list under its filters), optionally with ``rerun``: a pair that already has the current model's
version is made again in its place (``rerun_version_target``).
"""

from __future__ import annotations

import argparse
import logging
import sys
import time
from collections import Counter
from collections.abc import Callable
from typing import Any

from lfd_llm.client import LLMUnavailable
from sqlalchemy import select
from sqlalchemy.exc import OperationalError
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.core.llm import get_llm
from app.crons.jobs.vocab_lemma_candidates import (
    lemma_needing_version,
    rerun_version_target,
)
from app.crons.lib import db_target_line
from app.crons.prefill_controls import PrefillRunContext
from app.crons.prefill_scope import scheduled_items
from app.crons.summary import RunBreakdown, concept_topics, set_run_summary
from app.models.concept import Concept
from app.services.ai_model_service import current_model
from app.services.lemma_service.generation import run_batch_lemma_generation_sync
from app.services.lemma_service.generation_batch import (
    BATCH_SIZE,
    PARALLEL_CALLS,
    BatchCard,
    generate_lemmas_batched_sync,
)
from app.services.lemma_service.generation_usage import (
    LemmaGenerationRunStats,
    print_lemma_generation_run_report,
)

logger = logging.getLogger(__name__)
GENERATION_ATTEMPTS = 3
GENERATION_RETRY_BACKOFF_SECONDS = 1.0


def _print_language_breakdown(rows: list[tuple[int, str]]) -> None:
    counts = Counter(lang for _cid, lang in rows)
    if not counts:
        print("Candidates per language: (none)", flush=True)
        return
    print("Candidates per language (in the order they come):", flush=True)
    for rank, lang in enumerate(dict.fromkeys(lang for _cid, lang in rows), start=1):
        print(f"  {rank}. {lang}: {counts[lang]}", flush=True)


def run(
    session: Session,
    *,
    max_items: int,
    items: list[tuple[int, str]],
    dry_run: bool = False,
    cost_stats: LemmaGenerationRunStats | None = None,
    run_context: PrefillRunContext | None = None,
    rerun: bool = False,
    label: str = "admin list",
) -> dict[str, Any]:
    ctx = run_context or PrefillRunContext()
    candidates = [(int(cid), str(lang).lower()) for cid, lang in items]
    n_candidates = len(candidates)

    print("=== vocab_lemma: start overview ===", flush=True)
    print(db_target_line(settings.database_url), flush=True)
    print(f"Lemma model: {current_model('text')}", flush=True)
    print(f"Candidates: {n_candidates} ({label}{', rerun' if rerun else ''})", flush=True)
    _print_language_breakdown(candidates)
    print(
        f"Processing mode: {'dry-run' if dry_run else 'generate'}",
        flush=True,
    )
    print(
        f"Max items: {max_items} {'(listings)' if dry_run else '(successful generations)'} "
        f"| dry_run={dry_run}",
        flush=True,
    )
    print("=== vocab_lemma: begin items ===", flush=True)
    logger.info(
        "vocab_lemma starting: candidates=%s max_items=%s dry_run=%s",
        n_candidates,
        max_items,
        dry_run,
    )

    stats: dict[str, Any] = {
        "candidates": n_candidates,
        "processed": 0,
        "filled": 0,
        "errors": 0,
        "skipped": 0,
        "dry_run_list_len": 0,
    }
    # Made and failed per concept and language, for the run's note in Ops (per topic there).
    breakdown = RunBreakdown(current_model("text"))
    # Cards wait here and go to the model BATCH_SIZE at a time per language (generation_batch).
    pending: list[tuple[int, str, str, str | None, str | None, int | None]] = []
    flush_size = BATCH_SIZE * PARALLEL_CALLS

    def _flush() -> None:
        if not pending or stats.get("unavailable"):
            pending.clear()
            return
        by_lang: dict[str, list[tuple[int, str, str, str | None, str | None, int | None]]] = {}
        for row in pending:
            by_lang.setdefault(row[1], []).append(row)
        pending.clear()
        for lang, rows in by_lang.items():
            try:
                done, usage = generate_lemmas_batched_sync(
                    lang,
                    [BatchCard(cid, term, desc, attr, version) for cid, _l, term, desc, attr, version in rows],
                    should_stop=ctx.cancelled,
                )
            except LLMUnavailable as e:
                # Out of credits or a refused key: every card would fail the same way, so the
                # run stops here instead of retrying each card, and says why.
                stats["unavailable"] = str(e)
                left = [r for rs in list(by_lang.values())[list(by_lang).index(lang):] for r in rs]
                stats["errors"] += len(left)
                for row in left:
                    breakdown.add(row[0], row[1], False)
                    ctx.item_done(False)
                print(f"STOPPED: {e}", file=sys.stderr, flush=True)
                logger.error("vocab_lemma stopped, OpenAI unavailable: %s", e)
                return
            except Exception as e:
                logger.warning("vocab_lemma batch failed language=%s: %s", lang, e)
                done, usage = set(), None
            if cost_stats is not None and usage:
                cost_stats.add_batch_total_usage(usage)
            for cid, _l, term, desc, attr, version in rows:
                ok = cid in done or (
                    not ctx.cancelled() and _generate_one(cid, lang, term, desc, attr, version)
                )
                ctx.item_done(ok)
                breakdown.add(cid, lang, ok)
                if ok:
                    stats["filled"] += 1
                    if cost_stats is not None:
                        cost_stats.lemmas_generated += 1
                    print(f'"{term}" -> {lang} | OK', flush=True)
                else:
                    stats["errors"] += 1

    def _generate_one(concept_id, language_code, concept_term, concept_description,
                      concept_attribution, version_of=None) -> bool:
        """The one-card path, for a card the batch left out or got wrong."""
        try:
            for attempt in range(1, GENERATION_ATTEMPTS + 1):
                response = run_batch_lemma_generation_sync(
                    term=concept_term,
                    target_language_codes=[language_code],
                    description=concept_description,
                    attribution=concept_attribution,
                    concept_id=concept_id,
                    user_id=None,
                    notify_card_ready=False,
                    generate_audio=False,
                    schedule_grammar_breakdown_prefill_enabled=False,
                    version_of_lemma_id=version_of,
                )
                if cost_stats is not None and response.total_token_usage:
                    cost_stats.add_batch_total_usage(response.total_token_usage)
                if response.lemmas:
                    return True
                if attempt < GENERATION_ATTEMPTS:
                    time.sleep(GENERATION_RETRY_BACKOFF_SECONDS * attempt)
            print(
                f'concept_id={concept_id} "{concept_term}" -> {language_code} | '
                "ERROR: generation returned no lemmas",
                file=sys.stderr,
                flush=True,
            )
        except Exception as e:
            print(
                f'concept_id={concept_id} "{concept_term}" -> {language_code} | '
                f"ERROR: {type(e).__name__}: {e}",
                file=sys.stderr,
                flush=True,
            )
        return False


    for concept_id, language_code in candidates:
        if ctx.cancelled():
            stats["cancelled"] = True
            print("Cancelled by request.", flush=True)
            break
        if stats.get("unavailable"):
            break
        if not dry_run and stats["filled"] + len(pending) >= max_items:
            break
        if not dry_run and stats["errors"] >= max_items:
            logger.warning(
                "vocab_lemma stopping after %s failed generations (max_items=%s)",
                stats["errors"],
                max_items,
            )
            break
        if dry_run and stats["dry_run_list_len"] >= max_items:
            break

        stats["processed"] += 1

        concept_row, read_error = None, None
        for attempt in (1, 2):
            try:
                concept_row = session.exec(
                    select(Concept.term, Concept.description, Concept.attribution).where(Concept.id == concept_id)
                ).first()
                read_error = None
                break
            except OperationalError as e:
                read_error = e
                logger.warning("vocab_lemma DB error reading concept_id=%s (attempt %s): %s", concept_id, attempt, e)
                session.rollback()
        if read_error is not None:
            stats["errors"] += 1
            breakdown.add(concept_id, language_code, False)
            print(
                f'concept_id={concept_id} -> {language_code} | '
                f"ERROR: database connection dropped while reading concept: {read_error}",
                file=sys.stderr,
                flush=True,
            )
            continue

        # End read-only transaction before potentially long LLM call so the session
        # does not hold a stale connection across 60s+ external requests.
        session.rollback()

        if concept_row is None:
            stats["skipped"] += 1
            logger.warning("vocab_lemma skipped concept_id=%s: concept missing", concept_id)
            continue

        concept_term_raw, concept_description, concept_attribution = concept_row
        concept_term = (concept_term_raw or "").strip() or "(empty concept term)"
        if dry_run:
            print(f'[dry-run] "{concept_term}" -> {language_code}', flush=True)
            stats["dry_run_list_len"] += 1
            continue

        version_of = (
            rerun_version_target(session, concept_id, language_code)
            if rerun
            else lemma_needing_version(session, concept_id, language_code)
        )
        session.rollback()
        pending.append((concept_id, language_code, concept_term, concept_description,
                        concept_attribution, version_of))
        if len(pending) >= flush_size:
            _flush()

    if not ctx.cancelled():
        _flush()

    unavailable = stats.get("unavailable")
    set_run_summary(
        f"made {stats['filled']} lemmas · failed {stats['errors']}"
        + (" · stopped: OpenAI unavailable (credits or key)" if unavailable else ""),
        unavailable,
        breakdown.table(concept_topics(breakdown.keys())),
    )
    return stats


def _drop_stale_audio() -> None:
    """Clips that say a word its lemma no longer shows (made again since, with another word)
    go, so they are made again on their next play (``audio_clips.delete_stale_clips``). Never
    stops the run."""
    from app.services.lemma_service.audio_clips import delete_stale_clips

    try:
        with Session(engine) as session:
            removed = delete_stale_clips(session)
            session.commit()
        if removed:
            print(f"Removed {removed} audio clips of words that changed.", flush=True)
    except Exception:
        logger.exception("vocab_lemma could not remove stale audio clips")


def run_prefill_job(
    *,
    max_items: int = 100,
    languages: list[str] | None = None,
    topics: list[str | int] | None = None,
    dry_run: bool = False,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    on_item: Callable[[bool], None] | None = None,
    items: list[tuple[int, str]] | None = None,
    rerun: bool = False,
) -> int:
    if languages is not None and len(languages) == 0:
        print("ERROR: languages list must be non-empty when provided", file=sys.stderr)
        return 1
    if topics is not None and len(topics) == 0:
        print("ERROR: topics list must be non-empty when provided", file=sys.stderr)
        return 1
    if not dry_run and not get_llm().configured:
        print(
            "ERROR: OPENAI_API_KEY is not configured; skipping vocab_lemma",
            file=sys.stderr,
            flush=True,
        )
        logger.error("vocab_lemma aborted: OPENAI_API_KEY not configured")
        return 1
    if not dry_run:
        _drop_stale_audio()
    label = "admin list"
    if items is None:
        label = "scheduled"
        try:
            items = scheduled_items("lemma", topics=topics, languages=languages, max_items=max_items)
        except ValueError as e:
            print(f"ERROR: {e}", file=sys.stderr)
            return 1
        except Exception:
            logger.exception("vocab_lemma could not list its work")
            return 1

    # Keep cron terminal output clean: only warnings/errors from Python logging.
    logging.basicConfig(level=logging.WARNING, format="%(levelname)s %(message)s")
    # Silence verbose service logs during bulk generation; cron prints its own concise lines.
    for noisy_logger in (
        "app.api.v1.endpoints.lemma_generation",
        "app.services.lemma_service.generation",
        "app.services.audio_service",
        "app.services.lemma_service.service",
        "app.services.grammar_breakdown_service.card_prefill",
        "app.services.grammar_breakdown_service.service",
    ):
        logging.getLogger(noisy_logger).setLevel(logging.ERROR)
    cost_stats = LemmaGenerationRunStats()
    run_context = PrefillRunContext(should_cancel=should_cancel, log_line=log_line, on_item=on_item)
    exit_code = 0
    started = time.monotonic()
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
        duration_s = time.monotonic() - started
        print("=== vocab_lemma: end overview ===", flush=True)
        print(
            f"Candidates={stats.get('candidates', 0)} | Processed={stats.get('processed', 0)} | "
            f"Done={stats.get('filled', 0)} | Failed={stats.get('errors', 0)} | "
            f"Skipped={stats.get('skipped', 0)} | DryRunLines={stats.get('dry_run_list_len', 0)}",
            flush=True,
        )
        logger.info(
            "vocab_lemma done: candidates=%s processed=%s filled=%s errors=%s skipped=%s "
            "dry_run_lines=%s duration_s=%.3f",
            stats.get("candidates", 0),
            stats.get("processed", 0),
            stats.get("filled", 0),
            stats.get("errors", 0),
            stats.get("skipped", 0),
            stats.get("dry_run_list_len", 0),
            duration_s,
        )
    except KeyboardInterrupt:
        cost_stats.interrupted = True
        logger.warning("Interrupted by user (KeyboardInterrupt)")
        exit_code = 130
    except Exception:
        logger.exception("vocab_lemma job failed")
        exit_code = 1
    finally:
        if not dry_run:
            print_lemma_generation_run_report(cost_stats)
    return exit_code


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Make the lemmas the current text model has not made yet, in priority order",
    )
    parser.add_argument(
        "--max-items",
        type=int,
        default=100,
        help="Maximum successful lemma generations this run (default 100)",
    )
    parser.add_argument(
        "--languages",
        nargs="*",
        default=None,
        metavar="CODE",
        help="Only these lemma languages (e.g. nl jp)",
    )
    parser.add_argument(
        "--topics",
        nargs="*",
        default=None,
        metavar="ID_OR_NAME",
        help='Only concepts on these topics (numeric id, exact name, or regex, e.g. 12 "A1 Vocab" "A1 Vocab.*")',
    )
    parser.add_argument("--dry-run", action="store_true", help="List prioritized work without generating lemmas")
    args = parser.parse_args()
    if args.languages is not None and len(args.languages) == 0:
        print("ERROR: --languages requires at least one code", file=sys.stderr)
        return 1
    if args.topics is not None and len(args.topics) == 0:
        print("ERROR: --topics requires at least one id or name", file=sys.stderr)
        return 1
    return run_prefill_job(
        max_items=max(1, args.max_items),
        languages=args.languages,
        topics=args.topics,
        dry_run=args.dry_run,
    )


if __name__ == "__main__":
    raise SystemExit(main())
