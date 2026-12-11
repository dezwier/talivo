"""What the grammar article and grammar quiz cron jobs share: the catalog generation filter,
pair arguments and the command line."""

from __future__ import annotations

import argparse
import logging
import sys
from typing import Any, Callable

from sqlmodel import Session

from app.core.database import engine
from app.models.grammar_catalog import DEFAULT_GRAMMAR_GENERATION_MODEL
from app.services.grammar_catalog_service.catalog_version import latest_catalog_model_for_pair
from app.services.grammar_catalog_service.pair import normalize_max_per_run, parse_grammar_pair_stem


def normalize_model_arg(model_name: str | None) -> str | None:
    model = str(model_name or "").strip()
    return model or None


def generation_model(value: str | None) -> str:
    return str(value or "").strip() or DEFAULT_GRAMMAR_GENERATION_MODEL


def restrict_to_latest_generation(session: Session, features: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Keep only rows of each pair's latest catalog generation."""
    latest: dict[tuple[str, str], str] = {}
    for feat in features:
        key = (feat["native_language_code"], feat["learning_language_code"])
        if key in latest:
            continue
        model = latest_catalog_model_for_pair(session, native_language_code=key[0], learning_language_code=key[1])
        if model:
            latest[key] = model
    return [
        feat
        for feat in features
        if feat.get("model") == latest.get((feat["native_language_code"], feat["learning_language_code"]))
    ]


def pair_stem(feat: dict[str, Any]) -> str:
    return f"{feat['native_language_code']}-{feat['learning_language_code']}"


def planned_count(candidate_count: int, max_features: int | None, max_pairs: int | None) -> int:
    n = candidate_count
    if max_features is not None:
        n = min(n, max_features)
    if max_pairs is not None:
        n = min(n, max_pairs)
    return n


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
    rerun_help: str | None = None,
) -> int:
    """The shared command line: `thing` is what one run writes ("articles", "quizzes").
    With ``rerun_help`` there is a ``--rerun`` flag, passed to ``job`` as ``rerun``."""
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("--overwrite", action="store_true", help=overwrite_help)
    if rerun_help:
        parser.add_argument("--rerun", action="store_true", help=rerun_help)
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
    extra = {"rerun": args.rerun} if rerun_help else {}
    return job(
        overwrite=args.overwrite, pairs=args.pairs, native=args.native, learning=args.learning,
        model_name=args.model, max_features=args.max_features, max_pairs=args.max_pairs, **extra,
    )
