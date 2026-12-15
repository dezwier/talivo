"""Command line of the grammar breakdown prefill: ``python -m app.crons.jobs.grammar_breakdown_prefill``."""

from __future__ import annotations

import argparse
import sys

from .job import run_prefill_job


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Make the grammar breakdowns the current text model has not made yet, in priority order"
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
        help="Only these lemma languages (e.g. nl jp)",
    )
    parser.add_argument(
        "--topics",
        nargs="+",
        default=None,
        metavar="ID_OR_NAME",
        help="Only lemmas on these topics (numeric id, exact name, or regex)",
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

    return run_prefill_job(
        max_items=max(1, args.max_items),
        languages=args.languages,
        topics=args.topics,
        dry_run=args.dry_run,
    )
