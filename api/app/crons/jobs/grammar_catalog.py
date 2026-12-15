"""
Generate a grammar catalog YAML + DB rows for one native–learning pair via the LLM.

Writes api/assets/yaml/grammar_catalog/{native}-{learning}.yaml and upserts
grammar_catalog through upsert_catalog_for_pair.

Run from the api/ directory:
  python -m app.crons.jobs.grammar_catalog --pairs nl-it
  python -m app.crons.runner --job grammar_catalog

The scheduled job runs daily at 02:00 UTC (max 1 catalog). Without --pairs it
generates for user language pairs, busiest first (most users with that
native–learning pair).
Only pairs without any catalog are made, unless --rerun-older (also pairs whose latest catalog
another text model wrote) or --overwrite (scoped to that pair and generation label; other
generations are kept). A new catalog is a new generation, labelled with the text model
(grammar_catalog.model, and .llm_model the model that wrote it): a new lesson list whose lessons
and quizzes all start missing; learners on the pair keep theirs, new learners get the new one
(guide_catalog.py). The admin's Guides tab ("Generate catalogs") runs this job with
--rerun-older on the pairs it lists. YAML is the latest snapshot. Each run generates at most
1 catalog (`--max`; `0` = unlimited).

Options:
  --pairs / --native --learning   Optional pair filter(s). Default: user pairs.
  --overwrite   Replace YAML and catalog rows for this pair and current model.
                Also deletes articles, lemma tags, and user article progress
                for that generation only.
  --dry-run     Print the pair/path/prompt; do not call the LLM or write.
  --count       Minimum lesson count (default 100); catalogs may be larger.
  --max         Max catalogs to generate this run (default 1; 0 = unlimited).
"""
from __future__ import annotations

import argparse
import logging
import sys
from collections.abc import Callable
from pathlib import Path

from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import db_target_line
from app.crons.prefill_controls import PrefillRunContext
from app.crons.summary import set_run_summary
from app.models.grammar_catalog import DEFAULT_GRAMMAR_GENERATION_MODEL
from app.models.language import Language
from app.services.ai_model_service import current_model
from app.services.grammar_catalog_service.catalog_upsert import (
    count_catalog_for_pair,
    upsert_catalog_for_pair,
)
from app.services.grammar_catalog_service.generate_prompt import (
    build_catalog_generation_prompt,
    build_catalog_repair_prompt,
)
from app.services.grammar_catalog_service.guide_catalog import catalog_models, catalog_state
from app.services.grammar_catalog_service.pair import (
    GrammarPair,
    list_user_language_pairs,
    normalize_max_per_run,
    parse_grammar_pair_stem,
    rank_pairs_by_busyness,
)
from app.services.grammar_catalog_service.yaml_io import (
    DEFAULT_YAML_DIR,
    catalog_entries_from_features,
    features_from_llm_payload,
    write_catalog_yaml,
    yaml_path_for_pair,
)
from app.services.llm_service import call_llm_json

logger = logging.getLogger(__name__)

_DEFAULT_COUNT = 100
_DEFAULT_MAX_PER_RUN = 1
_MAX_OUTPUT_TOKENS = 32768
_CATALOG_REPAIR_ATTEMPTS = 1


def _language_name(session: Session, code: str) -> str:
    lang = session.get(Language, code)
    if lang is None or not lang.name:
        raise ValueError(f"language code {code!r} is not in the languages table")
    return str(lang.name)


def resolve_generate_pairs(
    session: Session,
    *,
    pairs: list[str] | None,
    native: str | None,
    learning: str | None,
) -> list[GrammarPair]:
    """Explicit --pairs, native+learning, or user language pairs (busiest first)."""
    n = (native or "").strip().lower() or None
    t = (learning or "").strip().lower() or None
    if pairs:
        selected = [parse_grammar_pair_stem(p) for p in pairs]
    elif n and t:
        selected = [GrammarPair(native=n, learning=t)]
    else:
        selected = list_user_language_pairs(session)
        if n:
            selected = [p for p in selected if p.native == n]
        if t:
            selected = [p for p in selected if p.learning == t]
    return rank_pairs_by_busyness(session, selected)


def _already_present(
    session: Session,
    pair: GrammarPair,
    model_name: str | None = None,
    *,
    rerun_older: bool = False,
) -> str | None:
    """Why ``pair`` is skipped without --overwrite: it has a catalog (with ``rerun_older``: one
    by the current text model, or a generation labelled ``model_name`` already)."""
    row_count = count_catalog_for_pair(session, pair)
    if row_count == 0:
        return None
    if not rerun_older:
        return f"SKIP {pair.stem}: it has a catalog ({row_count} rows); use --rerun-older or --overwrite"
    if model_name and count_catalog_for_pair(session, pair, model=model_name) > 0:
        return f"SKIP {pair.stem}: it has a {model_name} generation already"
    if catalog_state(pair.stem, catalog_models(session)) == "current":
        return f"SKIP {pair.stem}: its catalog is by the current model"
    return None


def _feature_names(features: list[dict[str, str]]) -> list[str]:
    names: list[str] = []
    seen: set[str] = set()
    for item in features:
        raw = str(item.get("name") or "").strip()
        if not raw or raw in seen:
            continue
        seen.add(raw)
        names.append(raw)
    return names


def _merge_usage(base: dict, extra: dict) -> dict:
    out = dict(base)
    for key in ("prompt_tokens", "output_tokens", "total_tokens", "cost_usd"):
        out[key] = (base.get(key) or 0) + (extra.get(key) or 0)
    return out


# A catalog is the longest answer there is: the slow client waits up to 10 minutes.
_LLM_KWARGS = {"feature": "grammar_catalog", "max_output_tokens": _MAX_OUTPUT_TOKENS, "slow": True}


def _entries_from_llm_features(
    pair: GrammarPair,
    *,
    count: int,
    model_name: str,
    native_name: str,
    learning_name: str,
    llm_data: object,
    usage: dict,
) -> tuple[list, dict]:
    features = features_from_llm_payload(llm_data)
    last_error: ValueError | None = None
    for attempt in range(_CATALOG_REPAIR_ATTEMPTS + 1):
        try:
            return catalog_entries_from_features(features, count=count, source=pair.stem), usage
        except ValueError as exc:
            last_error = exc
            if attempt >= _CATALOG_REPAIR_ATTEMPTS:
                break
            print(f"  catalog rejected ({exc}); requesting repair lessons", flush=True)
            extra_data, extra_usage = call_llm_json(
                prompt=build_catalog_repair_prompt(
                    native_name=native_name,
                    learning_name=learning_name,
                    native_code=pair.native,
                    learning_code=pair.learning,
                    error=str(exc),
                    existing_names=_feature_names(features),
                    count=count,
                ),
                log_context=f"grammar_catalog:{pair.stem}:repair",
                **_LLM_KWARGS,
            )
            extra_features = features_from_llm_payload(extra_data)
            features = list(features) + list(extra_features)
            usage = _merge_usage(usage, extra_usage)
    assert last_error is not None
    raise last_error


def _generate_one(
    session: Session,
    pair: GrammarPair,
    *,
    count: int,
    overwrite: bool,
    dry_run: bool,
    model_name: str,
    yaml_dir: Path,
    rerun_older: bool = False,
) -> str:
    yaml_path = yaml_path_for_pair(pair.stem, yaml_dir)
    if not overwrite:
        skip = _already_present(session, pair, model_name, rerun_older=rerun_older)
        if skip:
            print(skip, flush=True)
            return "skipped"

    native_name = _language_name(session, pair.native)
    learning_name = _language_name(session, pair.learning)
    prompt = build_catalog_generation_prompt(
        native_name=native_name,
        learning_name=learning_name,
        native_code=pair.native,
        learning_code=pair.learning,
        count=count,
    )
    print(
        f"── {pair.stem} | N={native_name} T={learning_name} | "
        f"count={count} | yaml={yaml_path} ──",
        flush=True,
    )
    if dry_run:
        print(f"  DRY-RUN prompt_chars={len(prompt)} (no LLM call, no write)", flush=True)
        return "dry_run"

    llm_data, usage = call_llm_json(
        prompt=prompt,
        log_context=f"grammar_catalog:{pair.stem}",
        **_LLM_KWARGS,
    )
    entries, usage = _entries_from_llm_features(
        pair,
        count=count,
        model_name=model_name,
        native_name=native_name,
        learning_name=learning_name,
        llm_data=llm_data,
        usage=usage,
    )
    try:
        write_catalog_yaml(yaml_path, entries)
        print(f"  wrote {yaml_path} ({len(entries)} lessons)", flush=True)
    except OSError as exc:
        logger.warning("Could not write YAML %s: %s", yaml_path, exc)
        print(f"  WARN YAML write failed ({exc}); continuing with DB upsert", flush=True)

    status, inserted = upsert_catalog_for_pair(
        session,
        pair,
        entries,
        overwrite=overwrite,
        model=model_name,
        llm_model=str(usage.get("model_name") or "").strip() or current_model("text"),
    )
    print(
        f"  OK db {status} inserted={inserted} lessons={len(entries)} "
        f"| tokens={usage.get('total_tokens', 0)} cost=${usage.get('cost_usd', 0):.6f}",
        flush=True,
    )
    return "generated"


def run(
    session: Session,
    *,
    pairs: list[str] | None,
    native: str | None,
    learning: str | None,
    overwrite: bool,
    dry_run: bool,
    count: int,
    model_name: str,
    yaml_dir: Path | None = None,
    max_pairs: int | None = None,
    ctx: PrefillRunContext | None = None,
    rerun_older: bool = False,
) -> int:
    ctx = ctx or PrefillRunContext()
    resolved = resolve_generate_pairs(
        session, pairs=pairs, native=native, learning=learning
    )
    if not resolved:
        print("No matching language pairs. Nothing to do.", flush=True)
        set_run_summary("No matching pairs")
        return 0
    directory = yaml_dir if yaml_dir is not None else DEFAULT_YAML_DIR
    print(f"Using model: {model_name}", flush=True)
    print(db_target_line(settings.database_url), flush=True)

    if overwrite:
        candidates = list(resolved)
        already_present = 0
    else:
        candidates = [
            p
            for p in resolved
            if _already_present(session, p, model_name, rerun_older=rerun_older) is None
        ]
        already_present = len(resolved) - len(candidates)
    if not candidates:
        print(
            f"Candidates: 0 catalogs to make (already present={already_present}). Nothing to do.",
            flush=True,
        )
        set_run_summary(f"0 catalogs to make (already present={already_present})")
        return 0

    queue = candidates if max_pairs is None else candidates[:max_pairs]
    extra = f" (already present={already_present})" if already_present else ""
    print(
        f"Candidates: {len(candidates)} catalogs to make ({'missing or by an older model' if rerun_older else 'missing'}); "
        f"will generate {len(queue)}{extra}",
        flush=True,
    )
    print(f"Pairs: {', '.join(p.stem for p in queue)}", flush=True)

    generated = skipped = failed = dry = 0
    errors: list[str] = []
    for pair in queue:
        if ctx.cancelled():
            print("Cancelled.", flush=True)
            break
        try:
            result = _generate_one(
                session,
                pair,
                count=count,
                overwrite=overwrite,
                dry_run=dry_run,
                model_name=model_name,
                yaml_dir=directory,
                rerun_older=rerun_older,
            )
        except Exception as exc:
            session.rollback()
            failed += 1
            ctx.item_done(False)
            errors.append(f"{pair.stem}: {exc}")
            print(f"ERROR {pair.stem}: {exc}", flush=True)
            continue
        ctx.item_done(result != "skipped")
        if result == "generated":
            generated += 1
        elif result == "skipped":
            skipped += 1
        else:
            dry += 1

    print(
        f"Done. generated={generated}, skipped={skipped}, dry_run={dry}, failed={failed}",
        flush=True,
    )
    set_run_summary(
        f"Pairs: {', '.join(p.stem for p in queue)}",
        f"generated={generated}, skipped={skipped}, failed={failed}",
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
    """An admin run (the Guides tab's button): these pair stems, in order, if still missing or by
    an older model."""
    ctx = PrefillRunContext(should_cancel=should_cancel, log_line=log_line, on_item=on_item)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    with Session(engine) as session:
        return run(
            session, pairs=list(items), native=None, learning=None, overwrite=False, dry_run=False,
            count=_DEFAULT_COUNT, model_name=current_model("text"), max_pairs=len(items), ctx=ctx,
            rerun_older=True,
        )


def run_catalog_job(
    *,
    pairs: list[str] | None = None,
    native: str | None = None,
    learning: str | None = None,
    overwrite: bool = False,
    dry_run: bool = False,
    count: int = _DEFAULT_COUNT,
    model_name: str | None = None,
    yaml_dir: Path | None = None,
    max_pairs: int | None = _DEFAULT_MAX_PER_RUN,
    rerun_older: bool = False,
) -> int:
    try:
        if pairs:
            [parse_grammar_pair_stem(p) for p in pairs]
    except ValueError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    if count < 1:
        print("ERROR: count must be >= 1", file=sys.stderr)
        return 1
    m = model_name
    if m is None or not str(m).strip():
        m = current_model("text") or DEFAULT_GRAMMAR_GENERATION_MODEL
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    with Session(engine) as session:
        return run(
            session,
            pairs=pairs,
            native=native.strip().lower() if native else None,
            learning=learning.strip().lower() if learning else None,
            overwrite=overwrite,
            dry_run=dry_run,
            count=count,
            model_name=m,
            yaml_dir=yaml_dir,
            max_pairs=normalize_max_per_run(max_pairs, default=_DEFAULT_MAX_PER_RUN),
            rerun_older=rerun_older,
        )


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate a grammar catalog YAML and DB rows for a native–learning pair"
    )
    parser.add_argument(
        "--pairs",
        nargs="*",
        default=None,
        metavar="NATIVE-LEARNING",
        help="Pair stems to generate (e.g. nl-it). Default: user language pairs, busiest first.",
    )
    parser.add_argument("--native", default=None, metavar="CODE", help="Native language code.")
    parser.add_argument(
        "--learning",
        default=None,
        metavar="CODE",
        help="Learning language code.",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Replace YAML and grammar_catalog rows for this pair and current model.",
    )
    parser.add_argument(
        "--rerun-older",
        action="store_true",
        help="Also make a new catalog for pairs whose latest one another text model wrote.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print what would run; do not call the LLM or write.",
    )
    parser.add_argument(
        "--count",
        type=int,
        default=_DEFAULT_COUNT,
        help=f"Minimum number of lessons (default {_DEFAULT_COUNT}); catalogs may be larger.",
    )
    parser.add_argument(
        "--max",
        "--max-pairs",
        dest="max_pairs",
        type=int,
        default=_DEFAULT_MAX_PER_RUN,
        metavar="N",
        help="Max catalogs to generate this run (default 1; 0 = unlimited).",
    )
    parser.add_argument(
        "--model",
        default=None,
        help=(
            "Catalog generation label stored in grammar_catalog.model "
            "(default: the current text model). The LLM is OPENAI_MODEL."
        ),
    )
    args = parser.parse_args()
    if args.pairs is not None and len(args.pairs) == 0:
        print("ERROR: --pairs requires at least one stem (e.g. --pairs nl-it)", file=sys.stderr)
        return 1
    return run_catalog_job(
        pairs=args.pairs,
        native=args.native,
        learning=args.learning,
        overwrite=args.overwrite,
        dry_run=args.dry_run,
        count=args.count,
        model_name=args.model,
        max_pairs=args.max_pairs,
        rerun_older=args.rerun_older,
    )


if __name__ == "__main__":
    raise SystemExit(main())
