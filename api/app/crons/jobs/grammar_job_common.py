"""What the grammar article and grammar quiz cron jobs share: the catalog generation filter,
pair arguments, their work list (``guide_queue``) and the command line."""

from __future__ import annotations

import argparse
import logging
import sys
from typing import Any, Callable

from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import db_target_line
from app.crons.summary import set_run_summary
from app.models.grammar_catalog import DEFAULT_GRAMMAR_GENERATION_MODEL
from app.services.grammar_catalog_service.guide_queue import GuideKind, GuidePlan, fetch_rows, plan
from app.services.grammar_catalog_service.pair import (
    filter_catalog_pairs,
    guide_queue_combo_lines,
    list_catalog_pairs,
    normalize_max_per_run,
    parse_grammar_pair_stem,
)

logger = logging.getLogger(__name__)


def normalize_model_arg(model_name: str | None) -> str | None:
    model = str(model_name or "").strip()
    return model or None


def generation_model(value: str | None) -> str:
    return str(value or "").strip() or DEFAULT_GRAMMAR_GENERATION_MODEL


def pair_stem(feat: dict[str, Any]) -> str:
    return f"{feat['native_language_code']}-{feat['learning_language_code']}"


def planned_count(candidate_count: int, max_features: int | None, max_pairs: int | None) -> int:
    n = candidate_count
    if max_features is not None:
        n = min(n, max_features)
    if max_pairs is not None:
        n = min(n, max_pairs)
    return n


def prepare_queue(
    session: Session,
    kind: GuideKind,
    *,
    thing: str,
    overwrite: bool,
    pairs: list[str] | None,
    native: str | None,
    learning: str | None,
    model_name: str | None = None,
    catalog_ids: list[int] | None = None,
) -> GuidePlan | None:
    """The job's work in order (``guide_queue.plan``), printed; None (summary set) when there is
    none. ``catalog_ids`` (an admin run): only those rows, in that order, while they still need it."""
    if catalog_ids is not None:
        pairs = native = learning = None
    selected, warnings = filter_catalog_pairs(list_catalog_pairs(session), pairs=pairs, native=native, learning=learning)
    for msg in warnings:
        logger.warning("%s", msg)
    if not selected:
        print("No matching native–learning pairs with grammar_catalog rows. Nothing to do.", flush=True)
        set_run_summary("No matching pairs")
        return None
    print(db_target_line(settings.database_url), flush=True)
    generation = normalize_model_arg(model_name)
    rows = fetch_rows(session, pairs=selected, generation=generation)
    print(f"Using catalog generation: {generation or 'latest per pair'}", flush=True)
    if not rows:
        print("No grammar_catalog features found. Nothing to do.", flush=True)
        set_run_summary("No catalog features")
        return None
    work = plan(session, kind, rows, overwrite=overwrite)
    if work.no_demand:
        print(f"Skipped {work.no_demand} catalog rows in pair+level combos with 0 users and 0 reads", flush=True)
    if catalog_ids is not None:
        by_id = {int(c["id"]): c for c in work.candidates}
        work.candidates = [by_id[i] for i in catalog_ids if i in by_id]
        if len(work.candidates) < len(catalog_ids):
            print(f"{len(catalog_ids) - len(work.candidates)} listed rows need no {thing} any more", flush=True)
    extra = ", ".join(
        f"{label}={n}" for label, n in (("already present", work.already), ("no article", work.no_article)) if n
    )
    extra = f" ({extra})" if extra else ""
    if not work.candidates:
        print(f"Candidates: 0 {thing} to make{extra}. Nothing to do.", flush=True)
        set_run_summary(f"0 {thing} to make{extra}")
        return None
    print(f"Candidates: {len(work.candidates)} {thing} to make{extra}", flush=True)
    return work


def combo_lines(rows: list[dict[str, Any]], work: GuidePlan) -> list[str]:
    return guide_queue_combo_lines(rows, work.busyness)


def parse_cli_pairs(raw: list[str] | None) -> list[str] | None:
    if raw is None:
        return None
    return [parse_grammar_pair_stem(p).stem for p in raw]


def run_job(
    run: Callable[..., Any],
    *,
    overwrite: bool,
    pairs: list[str] | None,
    native: str | None,
    learning: str | None,
    model_name: str | None,
    max_features: int | None,
    max_pairs: int | None,
    default_max: int,
    **extra: Any,
) -> int:
    """Check the arguments, then call `run(session, ...)` once (``extra`` is passed on).
    Returns the exit code."""
    if pairs is not None and len(pairs) == 0:
        print("ERROR: pairs list must be non-empty when provided", file=sys.stderr)
        return 1
    try:
        parsed_pairs = parse_cli_pairs(pairs)
    except ValueError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    with Session(engine) as session:
        run(
            session,
            overwrite=overwrite,
            pairs=parsed_pairs,
            native=native.strip().lower() if native else None,
            learning=learning.strip().lower() if learning else None,
            model_name=normalize_model_arg(model_name),
            max_features=max_features,
            max_pairs=normalize_max_per_run(max_pairs, default=default_max),
            **extra,
        )
    return 0


def main(
    job: Callable[..., int],
    *,
    description: str,
    thing: str,
    overwrite_help: str,
    default_max: int,
) -> int:
    """The shared command line: `thing` is what one run writes ("articles", "quizzes")."""
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("--overwrite", action="store_true", help=overwrite_help)
    parser.add_argument(
        "--pairs", nargs="*", default=None, metavar="NATIVE-LEARNING",
        help="Only generate for these pair stems (default: all catalog pairs).",
    )
    parser.add_argument("--native", default=None, metavar="CODE", help="Only pairs with this native language code.")
    parser.add_argument(
        "--learning", default=None, metavar="CODE", help="Only pairs with this learning language code."
    )
    parser.add_argument(
        "--model", default=None, help="Only this catalog generation (default: latest generation per pair)."
    )
    parser.add_argument(
        "--max-features", type=int, default=None,
        help=f"Stop after considering N candidates missing {thing}. Default: all.",
    )
    parser.add_argument(
        "--max", "--max-pairs", dest="max_pairs", type=int, default=default_max, metavar="N",
        help=f"Max {thing} to write this run (default {default_max}; 0 = unlimited).",
    )
    args = parser.parse_args()
    if args.pairs is not None and len(args.pairs) == 0:
        print("ERROR: --pairs requires at least one stem (e.g. --pairs en-it)", file=sys.stderr)
        return 1
    return job(
        overwrite=args.overwrite, pairs=args.pairs, native=args.native, learning=args.learning,
        model_name=args.model, max_features=args.max_features, max_pairs=args.max_pairs,
    )
