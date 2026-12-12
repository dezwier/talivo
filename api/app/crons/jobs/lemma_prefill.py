"""
Prefill missing/incomplete lemmas for concept-language combinations, with the current text model.

Candidate unit: (concept_id, language_code) where language_code is a user's learning language and:
- the user has dictionary visibility to the concept (owner/shared/public),
- the lemma for that concept-language is missing, incomplete (missing default script text,
  pronunciation script text, ipa, or description), or AI-made without a version of the current
  text model. That last kind gets the version only: its rows, id, user progress and audio stay,
  older versions stay as the fallback. So a new model needs no separate rerun.

Priority:
1) direct dictionary users (desc)
2) public topic name alphabetical (desc)
3) public-topic users as enrichment (desc)
4) concept_id (asc), language_code (asc)

Run from the api/ directory:
  python -m app.crons.jobs.lemma_prefill
  python -m app.crons.jobs.lemma_prefill --topics 12 34
  python -m app.crons.jobs.lemma_prefill --topics "A1 Vocab" "B2 Vocab"
  python -m app.crons.jobs.lemma_prefill --topics "A1 Vocab.*"
  python -m app.crons.runner --job lemma_prefill

On exit or KeyboardInterrupt, prints a token/cost report including implicit cache
(cached_content_token_count) and estimated USD cost (lfd-llm OpenAI rates).

Cards go to the model 25 at a time per language, four calls at once
(``generation_batch``); a card the batch leaves out or gets wrong is retried on its own.
The static rules lead every prompt, so batches of one language share the cached prefix.

The admin's Cards tab hands its own work list instead (``items``: (concept_id, language) pairs it
picked under its filters), optionally with ``rerun``: a pair that already has the current model's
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
from app.crons.jobs.lemma_prefill_candidates import (
    _candidate_rows,
    lemma_needing_version,
    rerun_version_target,
)
from app.crons.lib import db_target_line
from app.crons.prefill_controls import PrefillRunContext
from app.crons.summary import set_run_summary
from app.crons.topic_filter import resolve_topic_filter
from app.models.concept import Concept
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


def _language_priority_order(
    rows: list[tuple[int, str, int, int, int]],
) -> list[tuple[str, int, int, int]]:
    """
    Languages in generation order: first appearance in the already-prioritized
    candidate queue (direct users → public topic name → public users → ids).

    Returns (language_code, candidate_count, first_direct_users, first_public_users).
    """
    lang_counts: Counter[str] = Counter()
    first_metrics: dict[str, tuple[int, int]] = {}
    order: list[str] = []
    for _cid, lang, _total, direct_users, public_users in rows:
        lang_counts[lang] += 1
        if lang not in first_metrics:
            first_metrics[lang] = (int(direct_users), int(public_users))
            order.append(lang)
    return [
        (lang, lang_counts[lang], first_metrics[lang][0], first_metrics[lang][1])
        for lang in order
    ]


def _print_language_breakdown(rows: list[tuple[int, str, int, int, int]]) -> None:
    ranked = _language_priority_order(rows)
    if not ranked:
        print("Candidates per language: (none)", flush=True)
        logger.info("lemma_prefill candidates_per_language: empty")
        return
    print(
        "Candidates per language (generation order — direct users, then public "
        "topic name, then public-deck users):",
        flush=True,
    )
    payload: dict[str, dict[str, int]] = {}
    for rank, (lang, count, direct_users, public_users) in enumerate(ranked, start=1):
        payload[lang] = {
            "rank": rank,
            "count": count,
            "first_direct_users": direct_users,
            "first_public_users": public_users,
        }
        print(
            f"  {rank}. {lang}: {count} "
            f"(first candidate direct={direct_users} public={public_users})",
            flush=True,
        )
    logger.info("lemma_prefill candidates_per_language: %s", payload)


def run(
    session: Session,
    *,
    max_items: int,
    language_filter: set[str] | None,
    topic_filter: set[int] | None,
    dry_run: bool,
    cost_stats: LemmaGenerationRunStats | None = None,
    run_context: PrefillRunContext | None = None,
    items: list[tuple[int, str]] | None = None,
    rerun: bool = False,
) -> dict[str, Any]:
    ctx = run_context or PrefillRunContext()
    if items is not None:
        candidates = [(int(cid), str(lang).lower(), 0, 0, 0) for cid, lang in items]
    else:
        candidates = _candidate_rows(
            session,
            language_filter=language_filter,
            topic_filter=topic_filter,
        )
    n_candidates = len(candidates)

    print("=== lemma_prefill: start overview ===", flush=True)
    print(db_target_line(settings.database_url), flush=True)
    print(f"Lemma model: {get_llm().model}", flush=True)
    print(f"Candidates: {n_candidates}{' (admin list, rerun)' if rerun else ' (admin list)' if items is not None else ''}", flush=True)
    if topic_filter is not None:
        topic_ids = ", ".join(str(topic_id) for topic_id in sorted(topic_filter))
        print(f"Topic filter: {topic_ids}", flush=True)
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
    print("=== lemma_prefill: begin items ===", flush=True)
    logger.info(
        "lemma_prefill starting: candidates=%s max_items=%s dry_run=%s topic_filter=%s",
        n_candidates,
        max_items,
        dry_run,
        sorted(topic_filter) if topic_filter is not None else None,
    )

    stats: dict[str, Any] = {
        "candidates": n_candidates,
        "processed": 0,
        "filled": 0,
        "errors": 0,
        "skipped": 0,
        "dry_run_list_len": 0,
    }
    filled_by_lang: Counter[str] = Counter()
    # Cards wait here and go to the model BATCH_SIZE at a time per language (generation_batch).
    pending: list[tuple[int, str, str, str | None, str | None, int, int | None]] = []
    flush_size = BATCH_SIZE * PARALLEL_CALLS

    def _flush() -> None:
        if not pending or stats.get("unavailable"):
            pending.clear()
            return
        by_lang: dict[str, list[tuple[int, str, str, str | None, str | None, int, int | None]]] = {}
        for row in pending:
            by_lang.setdefault(row[1], []).append(row)
        pending.clear()
        for lang, rows in by_lang.items():
            try:
                done, usage = generate_lemmas_batched_sync(
                    lang,
                    [BatchCard(cid, term, desc, attr, version) for cid, _l, term, desc, attr, _u, version in rows],
                )
            except LLMUnavailable as e:
                # Out of credits or a refused key: every card would fail the same way, so the
                # run stops here instead of retrying each card, and says why.
                stats["unavailable"] = str(e)
                left = [r for rs in list(by_lang.values())[list(by_lang).index(lang):] for r in rs]
                stats["errors"] += len(left)
                for _row in left:
                    ctx.item_done(False)
                print(f"STOPPED: {e}", file=sys.stderr, flush=True)
                logger.error("lemma_prefill stopped, OpenAI unavailable: %s", e)
                return
            except Exception as e:
                logger.warning("lemma_prefill batch failed language=%s: %s", lang, e)
                done, usage = set(), None
            if cost_stats is not None and usage:
                cost_stats.add_batch_total_usage(usage)
            for cid, _l, term, desc, attr, users, version in rows:
                ok = cid in done or (
                    not ctx.cancelled() and _generate_one(cid, lang, term, desc, attr, users, version)
                )
                ctx.item_done(ok)
                if ok:
                    stats["filled"] += 1
                    filled_by_lang[lang] += 1
                    if cost_stats is not None:
                        cost_stats.lemmas_generated += 1
                    print(f'"{term}" -> {lang} | users={users} | OK', flush=True)
                else:
                    stats["errors"] += 1

    def _generate_one(concept_id, language_code, concept_term, concept_description,
                      concept_attribution, eligible_users, version_of=None) -> bool:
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
                f"users={eligible_users} | ERROR: generation returned no lemmas",
                file=sys.stderr,
                flush=True,
            )
        except Exception as e:
            print(
                f'concept_id={concept_id} "{concept_term}" -> {language_code} | '
                f"users={eligible_users} | ERROR: {type(e).__name__}: {e}",
                file=sys.stderr,
                flush=True,
            )
        return False


    for concept_id, language_code, eligible_users, direct_users, public_users in candidates:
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
                "lemma_prefill stopping after %s failed generations (max_items=%s)",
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
                logger.warning("lemma_prefill DB error reading concept_id=%s (attempt %s): %s", concept_id, attempt, e)
                session.rollback()
        if read_error is not None:
            stats["errors"] += 1
            print(
                f'concept_id={concept_id} -> {language_code} | users={eligible_users} | '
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
            logger.warning("lemma_prefill skipped concept_id=%s: concept missing", concept_id)
            continue

        concept_term_raw, concept_description, concept_attribution = concept_row
        concept_term = (concept_term_raw or "").strip() or "(empty concept term)"
        if dry_run:
            print(
                f'[dry-run] "{concept_term}" -> {language_code} | users={eligible_users}',
                flush=True,
            )
            logger.info(
                "lemma_prefill dry-run: concept_id=%s language=%s eligible_users=%s direct_users=%s public_users=%s",
                concept_id,
                language_code,
                eligible_users,
                direct_users,
                public_users,
            )
            stats["dry_run_list_len"] += 1
            continue

        version_of = (
            rerun_version_target(session, concept_id, language_code)
            if rerun
            else lemma_needing_version(session, concept_id, language_code)
        )
        session.rollback()
        pending.append((concept_id, language_code, concept_term, concept_description,
                        concept_attribution, eligible_users, version_of))
        if len(pending) >= flush_size:
            _flush()

    if not ctx.cancelled():
        _flush()

    unavailable = stats.get("unavailable")
    set_run_summary(
        f"filled={stats['filled']} failed={stats['errors']}"
        + (" | stopped: OpenAI unavailable (credits or key)" if unavailable else ""),
        unavailable
        or ", ".join(f"{lang} {n}" for lang, n in filled_by_lang.most_common())
        or None,
    )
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
            "ERROR: OPENAI_API_KEY is not configured; skipping lemma_prefill",
            file=sys.stderr,
            flush=True,
        )
        logger.error("lemma_prefill aborted: OPENAI_API_KEY not configured")
        return 1
    filter_set: set[str] | None = None
    if languages is not None:
        filter_set = {c.lower() for c in languages}
    topic_filter_set: set[int] | None = None
    if topics is not None:
        try:
            with Session(engine) as session:
                topic_filter_set = resolve_topic_filter(session, topics)
        except ValueError as e:
            print(f"ERROR: {e}", file=sys.stderr)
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
                language_filter=filter_set,
                topic_filter=topic_filter_set,
                dry_run=dry_run,
                cost_stats=cost_stats if not dry_run else None,
                run_context=run_context,
                items=items,
                rerun=rerun,
            )
        duration_s = time.monotonic() - started
        print("=== lemma_prefill: end overview ===", flush=True)
        print(
            f"Candidates={stats.get('candidates', 0)} | Processed={stats.get('processed', 0)} | "
            f"Done={stats.get('filled', 0)} | Failed={stats.get('errors', 0)} | "
            f"Skipped={stats.get('skipped', 0)} | DryRunLines={stats.get('dry_run_list_len', 0)}",
            flush=True,
        )
        logger.info(
            "lemma_prefill done: candidates=%s processed=%s filled=%s errors=%s skipped=%s "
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
        logger.exception("lemma_prefill job failed")
        exit_code = 1
    finally:
        if not dry_run:
            print_lemma_generation_run_report(cost_stats)
    return exit_code


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Prefill missing/incomplete lemmas prioritized by eligible users",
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
        help="Only candidates for these learning language codes (e.g. nl jp)",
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
