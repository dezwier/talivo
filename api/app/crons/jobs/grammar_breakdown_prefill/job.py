"""
Backfill `grammar_breakdown` for every (lemma, native) pair that is still missing a cache row,
for each (learning language, native) combo that at least one qualifying user has (learning ≠ native).
Candidates are **lemmas the user can see in the dictionary**: same visibility rules as
``apply_user_id_filter`` (own concepts, subscribed public topics, editable/shared topics)—**not**
``user_lemma_script`` rows (those are created when a lesson is completed / exercises run).

Counts are **aggregated across all users** with that (learning, native) pair (e.g. `nl -> lt` sums
every nl‑learner with native lt), not a single account.

Lesson-based priority still uses exercises tied to `user_lemma_script` (practice volume); lemmas never
practiced get zero lesson weight but remain eligible if dictionary-visible.

A `grammar_breakdown` row counts as cached only if it passes the same JSON validation as
`GET /grammar-breakdown/.../exists` (invalid or corrupt rows are treated as missing and will be
regenerated).

Uses the same `get_or_create_breakdown` path as the API (no daily quota). Prioritizes by:
1) dictionary-visible before public-topic enrichment
2) public topic name alphabetical (desc)
3) lesson sessions that included the lemma for users in that (learning, native) cohort (desc)
4) number of users with that learning–native pair (desc)
5) lemma_id (asc)

Run from the api/ directory:
  python -m app.crons.jobs.grammar_breakdown_prefill
  python -m app.crons.runner --job grammar_breakdown_prefill

On exit or KeyboardInterrupt, prints a token/cost report (implicit cache tokens and USD).
Work goes to the model 25 items per call, four calls at once (``grammar_breakdown_service.batch``),
words with their card's meaning; an item a batch leaves out is made one by one.

Options (CLI):
  --max-items N   Stop after N successful generations (default 100)
  --languages     Only lemma/target language codes (e.g. nl fr)
  --topics        Prioritize lemmas on these topics (id, exact name, or regex)
  --topics-only   With --topics, only lemmas on those topics
  --dry-run       Print ordered work list without calling the LLM
"""

from __future__ import annotations

import argparse
import logging
import sys
from collections import Counter
from typing import Any, Callable

from sqlalchemy import func, select
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import db_target_line
from app.crons.prefill_controls import PrefillRunContext, filter_lemma_rows_by_concept_allowlist
from app.crons.topic_filter import (
    filter_lemma_native_pairs_by_topics,
    format_topics_overview,
    lemma_ids_on_topics,
    resolve_topic_filter,
)
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.grammar_breakdown import GrammarBreakdown
from app.models.lemma import Lemma
from app.models.topic import Topic
from app.services.ai_model_service import current_model
from app.services.lemma_service.generation_usage import (
    LemmaGenerationRunStats,
    print_lemma_generation_run_report,
)
# After lemma_service: the breakdown package and lemma_service import each other.
from app.services.grammar_breakdown_service.batch import (
    BATCH_SIZE,
    PARALLEL_CALLS,
    generate_breakdowns_batched,
)
from app.services.grammar_breakdown_service.service import get_or_create_breakdown  # noqa: E402

from .batching import (
    _combo_counts,
    _print_combo_breakdown,
    _print_lemma_vs_card_rows,
    _print_source_mix,
    _queue_combo_counts,
)
from .llm_prompts import phrase_for_log
from .queries import (
    _fetch_missing_candidates,
    _fetch_public_deck_candidates,
    _invalid_breakdown_pairs_accessible,
    _lemma_and_card_counts_missing_by_combo,
    _lesson_counts_by_lemma_native,
    _pair_user_counts,
    _public_pair_user_counts,
)

logger = logging.getLogger(__name__)


def _build_ranked_candidates(
    session: Session,
    *,
    language_filter: set[str] | None,
    topics_only: set[int] | None,
    priority_topics: set[int] | None,
    concept_ids_allowlist: set[int] | None,
    never_overwrite: bool,
) -> list[tuple[int, str, str, int, int, int]]:
    pair_user_counts = _pair_user_counts(session)
    public_pair_user_counts = _public_pair_user_counts(session)
    lesson_counts = _lesson_counts_by_lemma_native(session)
    invalid_breakdown_pairs: set[tuple[int, str]] = set()
    if not never_overwrite:
        invalid_breakdown_pairs = _invalid_breakdown_pairs_accessible(
            session,
            pair_user_counts=pair_user_counts,
            language_filter=language_filter,
        )

    candidates = _fetch_missing_candidates(
        session,
        pair_user_counts=pair_user_counts,
        language_filter=language_filter,
        invalid_breakdown_pairs=invalid_breakdown_pairs,
    )
    public_candidates = _fetch_public_deck_candidates(
        session,
        pair_user_counts=public_pair_user_counts,
        language_filter=language_filter,
        invalid_breakdown_pairs=invalid_breakdown_pairs,
    )

    if topics_only is not None:
        candidates = filter_lemma_native_pairs_by_topics(session, candidates, topics_only)
        public_candidates = filter_lemma_native_pairs_by_topics(
            session, public_candidates, topics_only
        )

    ranked: list[tuple[int, str, str, int, int, int]] = []
    seen_ranked: set[tuple[int, str]] = set()
    for lemma_id, target, native in candidates:
        lc = lesson_counts.get((lemma_id, native), 0)
        uc = pair_user_counts.get((target, native), 0)
        ranked.append((lemma_id, target, native, lc, uc, 0))
        seen_ranked.add((lemma_id, native))

    for lemma_id, target, native in public_candidates:
        key = (lemma_id, native)
        if key in seen_ranked:
            continue
        lc = lesson_counts.get((lemma_id, native), 0)
        uc = public_pair_user_counts.get((target, native), 0)
        ranked.append((lemma_id, target, native, lc, uc, 1))
        seen_ranked.add(key)

    topic_name_by_lemma: dict[int, str] = {}
    on_priority_topics: set[int] = set()
    if ranked:
        lemma_ids = {lemma_id for lemma_id, _, _, _, _, _ in ranked}
        if priority_topics is not None:
            on_priority_topics = lemma_ids_on_topics(session, lemma_ids, priority_topics)
        topic_ids_for_name = priority_topics if priority_topics is not None else None
        topic_name_stmt = (
            select(
                Lemma.id,
                func.max(func.lower(func.trim(Topic.name))),
            )
            .select_from(Lemma)
            .join(Concept, Lemma.concept_id == Concept.id)
            .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
            .join(Topic, Topic.id == ConceptTopic.topic_id)
            .where(Lemma.id.in_(lemma_ids))
        )
        if topic_ids_for_name is not None:
            topic_name_stmt = topic_name_stmt.where(
                Topic.id.in_(list(topic_ids_for_name))
            )
        else:
            topic_name_stmt = topic_name_stmt.where(
                Topic.visibility == TopicVisibility.PUBLIC.value
            )
        for lemma_id_raw, topic_name_raw in session.exec(
            topic_name_stmt.group_by(Lemma.id)
        ).all():
            if lemma_id_raw is None:
                continue
            topic_name_by_lemma[int(lemma_id_raw)] = (topic_name_raw or "").strip().lower()

    ranked.sort(key=lambda r: r[0])
    ranked.sort(key=lambda r: r[4], reverse=True)
    ranked.sort(key=lambda r: r[3], reverse=True)
    ranked.sort(key=lambda r: topic_name_by_lemma.get(r[0], ""), reverse=True)
    ranked.sort(key=lambda r: r[5])
    if priority_topics is not None:
        ranked.sort(key=lambda r: 0 if r[0] in on_priority_topics else 1)

    ranked = filter_lemma_rows_by_concept_allowlist(
        session,
        ranked,
        concept_ids_allowlist,
    )

    if never_overwrite:
        filtered: list[tuple[int, str, str, int, int, int]] = []
        for lemma_id, target, native, lc, uc, source in ranked:
            existing_row = session.exec(
                select(GrammarBreakdown.id).where(
                    GrammarBreakdown.lemma_id == lemma_id,
                    func.lower(GrammarBreakdown.explanation_language_code) == native,
                    GrammarBreakdown.model == current_model("text"),
                )
            ).first()
            if existing_row is None:
                filtered.append((lemma_id, target, native, lc, uc, source))
        ranked = filtered

    return ranked


def count_prefill_candidates(
    session: Session,
    *,
    language_filter: set[str] | None,
    concept_ids_allowlist: set[int] | None,
    never_overwrite: bool = False,
) -> int:
    return len(
        _build_ranked_candidates(
            session,
            language_filter=language_filter,
            topics_only=None,
            priority_topics=None,
            concept_ids_allowlist=concept_ids_allowlist,
            never_overwrite=never_overwrite,
        )
    )


def run(
    session: Session,
    *,
    max_items: int,
    language_filter: set[str] | None,
    topics_only: set[int] | None,
    priority_topics: set[int] | None,
    dry_run: bool,
    cost_stats: LemmaGenerationRunStats | None = None,
    concept_ids_allowlist: set[int] | None = None,
    run_context: PrefillRunContext | None = None,
    never_overwrite: bool = False,
) -> dict[str, Any]:
    """Returns summary stats."""
    ctx = run_context or PrefillRunContext()
    invalid_breakdown_pairs: set[tuple[int, str]] = set()
    if not never_overwrite:
        invalid_breakdown_pairs = _invalid_breakdown_pairs_accessible(
            session,
            pair_user_counts=_pair_user_counts(session),
            language_filter=language_filter,
        )
    logger.info(
        "grammar_breakdown_prefill invalid_stored_pairs=%s (unusable JSON; counted as missing)",
        len(invalid_breakdown_pairs),
    )
    pair_user_counts = _pair_user_counts(session)
    ranked = _build_ranked_candidates(
        session,
        language_filter=language_filter,
        topics_only=topics_only,
        priority_topics=priority_topics,
        concept_ids_allowlist=concept_ids_allowlist,
        never_overwrite=never_overwrite,
    )
    combo_lemma_card_rows, _total_distinct_lemmas, total_card_rows = _lemma_and_card_counts_missing_by_combo(
        session,
        pair_user_counts=pair_user_counts,
        language_filter=language_filter,
        invalid_breakdown_pairs=invalid_breakdown_pairs,
    )

    n_candidates = len(ranked)
    batch_n = min(max_items, n_candidates) if n_candidates else 0
    queue_combo_rows = _queue_combo_counts(ranked) if ranked else Counter()
    counts_this_batch = _combo_counts(ranked[:batch_n]) if batch_n else Counter()

    print("=== grammar_breakdown_prefill: start overview ===", flush=True)
    print(db_target_line(settings.database_url), flush=True)
    if priority_topics is not None:
        print(
            f"Priority topics: {format_topics_overview(session, priority_topics)}",
            flush=True,
        )
        if topics_only is not None:
            print("Topics mode: only lemmas on listed topics", flush=True)
        else:
            print(
                "Topics mode: prioritize listed topics, then other candidates",
                flush=True,
            )
    if invalid_breakdown_pairs:
        print(
            f"Unusable stored grammar_breakdown row(s) (invalid JSON or shape; same as API not-cached): "
            f"{len(invalid_breakdown_pairs)} distinct (lemma, native) pair(s).",
            flush=True,
        )
    elif never_overwrite:
        print(
            "Skip-existing mode: rows with any stored grammar_breakdown are left unchanged.",
            flush=True,
        )
    print(
        "Note: cached grammar_breakdown is one per (lemma, native) — many users can share that cache line.",
        flush=True,
    )
    print(
        f"Work queue: {n_candidates} distinct lemma+native pair(s) to generate.",
        flush=True,
    )
    _print_source_mix(ranked)
    _print_combo_breakdown(
        "Per combo — queued rows as target_sentence_lang -> explanation_lang (all sources):",
        queue_combo_rows,
        log_key="queue_rows_by_combo",
    )
    print(
        "Direct dictionary stats only (not public enrichment): user–lemma rows = (user, lemma) "
        "visibility rows with missing/invalid cache, summed cohort-wide.",
        flush=True,
    )
    _print_lemma_vs_card_rows(
        "Per combo — direct dictionary rows as target_sentence_lang -> explanation_lang:",
        combo_lemma_card_rows,
        log_key="lemmas_vs_card_rows_by_combo",
    )
    if batch_n:
        note = (
            f"dry-run prints exactly {batch_n} row(s)"
            if dry_run
            else f"non-dry-run keeps trying until {max_items} success(es); may exceed {batch_n} rows on failures"
        )
        _print_combo_breakdown(
            f"This run (first {batch_n} priority rows) as target_sentence_lang -> explanation_lang ({note}):",
            counts_this_batch,
            log_key="first_batch_per_combo",
        )
    print(
        f"Will process up to {max_items} {'(dry-run listings)' if dry_run else 'successful breakdowns'} "
        f"| dry_run={dry_run}",
        flush=True,
    )
    print("=== grammar_breakdown_prefill: begin items ===", flush=True)
    logger.info(
        "grammar_breakdown_prefill starting: candidates=%s max_items=%s dry_run=%s batch_slots=%s",
        n_candidates,
        max_items,
        dry_run,
        batch_n,
    )

    stats: dict[str, Any] = {
        "candidates": n_candidates,
        "card_rows_missing_breakdown": total_card_rows,
        "processed": 0,
        "filled": 0,
        "errors": 0,
        "skipped": 0,
        "dry_run_list_len": 0,
    }

    # Work waits here and goes to the model BATCH_SIZE at a time (grammar_breakdown_service.batch);
    # what a batch leaves out is made one by one.
    pending: list[tuple[int, str, str, int, int, str]] = []

    def _flush() -> None:
        if not pending:
            return
        rows = list(pending)
        pending.clear()
        try:
            done, usage = generate_breakdowns_batched([(r[0], r[2]) for r in rows])
        except Exception as e:
            logger.warning("grammar_breakdown_prefill batch failed: %s", e)
            done, usage = set(), None
        if cost_stats is not None and usage:
            cost_stats.add_usage(usage, calls=int(usage.get("llm_calls") or 1))
        for lemma_id, target, native, lc, uc, phrase in rows:
            ok = (lemma_id, native) in done or (not ctx.cancelled() and _generate_one(lemma_id, native, phrase))
            if ok:
                stats["filled"] += 1
                if cost_stats is not None:
                    cost_stats.lemmas_generated += 1
                print(
                    f'"{phrase}" -> {target} | explain={native} | users={uc} | lessons={lc} | OK',
                    flush=True,
                )
            else:
                stats["errors"] += 1

    def _generate_one(lemma_id: int, native: str, phrase: str) -> bool:
        try:
            token_usage: dict[str, Any] = {}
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

    for lemma_id, target, native, lc, uc, _source in ranked:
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
                f'[dry-run] "{phrase}" -> {target} | explain={native} | users={uc} | lessons={lc}',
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

        if never_overwrite:
            existing_row = session.exec(
                select(GrammarBreakdown.id).where(
                    GrammarBreakdown.lemma_id == lemma_id,
                    func.lower(GrammarBreakdown.explanation_language_code) == native,
                    GrammarBreakdown.model == current_model("text"),
                )
            ).first()
            if existing_row is not None:
                stats["skipped"] += 1
                logger.info(
                    "grammar_breakdown_prefill skipped lemma_id=%s native=%s: row exists",
                    lemma_id,
                    native,
                )
                continue

        pending.append((lemma_id, target, native, lc, uc, phrase))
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
    topics_only: bool = False,
    dry_run: bool = False,
    concept_ids_allowlist: set[int] | None = None,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    never_overwrite: bool = False,
) -> int:
    if languages is not None and len(languages) == 0:
        print("ERROR: languages list must be non-empty when provided", file=sys.stderr)
        return 1
    if topics is not None and len(topics) == 0:
        print("ERROR: topics list must be non-empty when provided", file=sys.stderr)
        return 1
    filter_set: set[str] | None = None
    if languages is not None:
        filter_set = {c.lower() for c in languages}
    priority_topics_set: set[int] | None = None
    topics_only_set: set[int] | None = None
    if topics is not None:
        try:
            with Session(engine) as session:
                priority_topics_set = resolve_topic_filter(session, topics)
                if topics_only:
                    topics_only_set = priority_topics_set
        except ValueError as e:
            print(f"ERROR: {e}", file=sys.stderr)
            return 1

    # Keep cron output clean: terminal prints concise progress lines; logs only warn/error.
    logging.basicConfig(level=logging.WARNING, format="%(levelname)s %(message)s")
    for noisy_logger in (
        "app.services.grammar_breakdown_service.service",
        "app.services.grammar_breakdown_service.card_prefill",
    ):
        logging.getLogger(noisy_logger).setLevel(logging.ERROR)
    cost_stats = LemmaGenerationRunStats()
    run_context = PrefillRunContext(should_cancel=should_cancel, log_line=log_line)
    exit_code = 0
    try:
        with Session(engine) as session:
            stats = run(
                session,
                max_items=max_items,
                language_filter=filter_set,
                topics_only=topics_only_set,
                priority_topics=priority_topics_set,
                dry_run=dry_run,
                cost_stats=cost_stats if not dry_run else None,
                concept_ids_allowlist=concept_ids_allowlist,
                run_context=run_context,
                never_overwrite=never_overwrite,
            )
        print("=== grammar_breakdown_prefill: end overview ===", flush=True)
        print(
            f"Candidates={stats.get('candidates', 0)} | Processed={stats.get('processed', 0)} | "
            f"Done={stats['filled']} | Failed={stats['errors']} | "
            f"CardRowsMissingBreakdown={stats.get('card_rows_missing_breakdown', 0)} | "
            f"DryRunLines={stats.get('dry_run_list_len', 0)}",
            flush=True,
        )
        logger.info(
            "grammar_breakdown_prefill done: candidates=%s processed=%s card_rows=%s filled=%s errors=%s dry_run_lines=%s",
            stats.get("candidates", 0),
            stats.get("processed", 0),
            stats.get("card_rows_missing_breakdown", 0),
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


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Prefill grammar_breakdown cache (eligible user language pairs; priority uses lesson volume)"
    )
    parser.add_argument(
        "--max-items",
        type=int,
        default=100,
        help="Maximum breakdowns to generate this run (default 100)",
    )
    parser.add_argument(
        "--languages",
        nargs="*",
        default=None,
        metavar="CODE",
        help="Only lemmas whose language_code is one of these (e.g. nl jp)",
    )
    parser.add_argument(
        "--topics",
        nargs="+",
        default=None,
        metavar="ID_OR_NAME",
        help="Prioritize lemmas on these topics (numeric id, exact name, or regex)",
    )
    parser.add_argument(
        "--topics-only",
        action="store_true",
        help="With --topics, only lemmas on those topics",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="List prioritized work without calling the LLM",
    )
    args = parser.parse_args()
    if args.languages is not None and len(args.languages) == 0:
        print("ERROR: --languages requires at least one code", file=sys.stderr)
        return 1
    if args.topics_only and args.topics is None:
        print("ERROR: --topics-only requires --topics", file=sys.stderr)
        return 1

    return run_prefill_job(
        max_items=max(1, args.max_items),
        languages=args.languages,
        topics=args.topics,
        topics_only=args.topics_only,
        dry_run=args.dry_run,
    )
