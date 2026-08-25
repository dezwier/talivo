"""
Generate localized grammar articles onto `grammar_catalog` via Gemini.

Each call uses the same Gemini model that generated that catalog row. Default
queue is the latest catalog generation per pair; `--model` filters to one
generation. Temperature still comes from platform Article temperature.

Each grammar_catalog row is already a native–learning pair. For each row that
is missing article text (or with --overwrite), the script calls Gemini once and
stores title, article_description, and text on that catalog row.

Run from the api/ directory:
  python -m app.crons.jobs.grammar_articles
  python -m app.crons.runner --job grammar_articles

Options:
  --overwrite  When set, replaces title/article_description/text on each catalog row.
  --pairs      Only these pair stems (e.g. en-it).
  --native     Only pairs with this native language code.
  --learning   Only pairs with this learning language code.
  --model      Only this catalog generation (default: latest per pair).
  --max        Max articles to write this run (default 50; 0 = unlimited).
"""

from __future__ import annotations

import argparse
import logging
import sys
from collections import Counter
from datetime import datetime
from typing import Any, Optional
from urllib.parse import urlparse

from sqlalchemy import func, or_, select
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.models.grammar_catalog import (
    DEFAULT_GRAMMAR_GENERATION_MODEL,
    GrammarCatalog,
    catalog_has_article,
)
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.language import Language
from app.services.grammar_catalog_service.catalog_version import (
    latest_catalog_model_for_pair,
)
from app.services.grammar_catalog_service.pair import (
    GrammarPair,
    filter_catalog_pairs,
    list_catalog_pairs,
    normalize_max_per_run,
    parse_grammar_pair_stem,
    rank_pairs_by_busyness,
    DEFAULT_MAX_PER_RUN,
)
from app.services.grammar_catalog_service.quiz import clear_quiz_for_catalog
from app.services.grammar_catalog_service.yaml_io import CEFR_LEVELS
from app.services.llm_service import call_gemini_api
from app.services.platform_config import get_gemini_grammar_article_temperature
from app.services.scheduled_cron_run_service import set_run_summary

logger = logging.getLogger(__name__)
_CEFR_ORDER = {level: i for i, level in enumerate(CEFR_LEVELS)}
_DEFAULT_MAX_PER_RUN = DEFAULT_MAX_PER_RUN


def _db_target_line(database_url: str) -> str:
    if not database_url.strip():
        return "DATABASE_URL is empty — set it to your Railway Postgres URL (e.g. in api/.env)."
    if database_url.strip().lower().startswith("sqlite"):
        return f"SQLite: {database_url[:60]}{'…' if len(database_url) > 60 else ''}"
    try:
        normalized = database_url.replace("postgresql+asyncpg://", "postgresql://")
        p = urlparse(normalized)
        host = p.hostname or "?"
        name = (p.path or "").lstrip("/") or "?"
        return f"Postgres host={host!r} database={name!r}"
    except Exception:
        return "DATABASE_URL set (could not parse for display)."


def _language_name(session: Session, code: str, cache: dict[str, str]) -> str:
    code = (code or "").strip().lower()
    if not code:
        return ""
    if code in cache:
        return cache[code]
    lang = session.get(Language, code)
    name = lang.name if lang else code.upper()
    cache[code] = name
    return name


def _normalize_model_arg(model_name: str | None) -> str | None:
    model = str(model_name or "").strip()
    return model or None


def _generation_model(value: str | None) -> str:
    return str(value or "").strip() or DEFAULT_GRAMMAR_GENERATION_MODEL


def _restrict_to_latest_generation(
    session: Session, features: list[dict[str, Any]]
) -> list[dict[str, Any]]:
    latest: dict[tuple[str, str], str] = {}
    for feat in features:
        key = (feat["native_language_code"], feat["learning_language_code"])
        if key in latest:
            continue
        model = latest_catalog_model_for_pair(
            session,
            native_language_code=key[0],
            learning_language_code=key[1],
        )
        if model:
            latest[key] = model
    return [
        feat
        for feat in features
        if feat.get("model")
        == latest.get((feat["native_language_code"], feat["learning_language_code"]))
    ]


def _fetch_features(
    session: Session,
    *,
    pairs: list[GrammarPair],
    model: str | None = None,
) -> list[dict[str, Any]]:
    if not pairs:
        return []

    pair_filters = [
        (GrammarCatalog.native_language_code == p.native)
        & (GrammarCatalog.learning_language_code == p.learning)
        for p in pairs
    ]
    occurrences = func.count(GrammarCatalogLemma.lemma_id)

    stmt = (
        select(
            GrammarCatalog.id,
            GrammarCatalog.name,
            GrammarCatalog.description,
            GrammarCatalog.cefr,
            GrammarCatalog.step,
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
            GrammarCatalog.model,
            GrammarCatalog.text,
            occurrences.label("occurrences"),
        )
        .select_from(GrammarCatalog)
        .outerjoin(
            GrammarCatalogLemma,
            GrammarCatalogLemma.grammar_catalog_id == GrammarCatalog.id,
        )
        .where(or_(*pair_filters))
        .group_by(
            GrammarCatalog.id,
            GrammarCatalog.name,
            GrammarCatalog.description,
            GrammarCatalog.cefr,
            GrammarCatalog.step,
            GrammarCatalog.text,
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
            GrammarCatalog.model,
        )
    )
    if model:
        stmt = stmt.where(GrammarCatalog.model == model)

    rows = list(session.exec(stmt).all())
    features: list[dict[str, Any]] = []
    for row in rows:
        fid, name, desc, cefr, step, native, learning, catalog_model, text, occ = row
        features.append(
            {
                "id": int(fid),
                "name": str(name or "").strip(),
                "description": str(desc or "").strip(),
                "cefr": str(cefr or "").strip(),
                "step": int(step) if step is not None else None,
                "native_language_code": str(native or "").strip().lower(),
                "learning_language_code": str(learning or "").strip().lower(),
                "model": _generation_model(catalog_model),
                "text": str(text or "").strip(),
                "occurrences": int(occ or 0),
            }
        )

    pair_order = {p.stem: i for i, p in enumerate(pairs)}

    def sort_key(f: dict[str, Any]) -> tuple[int, int, int, int, str]:
        stem = f"{f['native_language_code']}-{f['learning_language_code']}"
        step = f["step"]
        # CEFR band first (A1…C2), then busiest pair, then lower step; missing last.
        has_step = 0 if step is None else 1
        return (
            _CEFR_ORDER.get(str(f["cefr"] or "").strip().upper(), 99),
            pair_order.get(stem, 10**9),
            -has_step,
            step or 0,
            f["name"],
        )

    features.sort(key=sort_key)
    return features


def _pair_stem(feat: dict[str, Any]) -> str:
    return f"{feat['native_language_code']}-{feat['learning_language_code']}"


def _is_candidate(feat: dict[str, Any], *, overwrite: bool) -> bool:
    if overwrite:
        return True
    return not bool(str(feat.get("text") or "").strip())


def _planned_count(candidate_count: int, max_features: int | None, max_pairs: int | None) -> int:
    n = candidate_count
    if max_features is not None:
        n = min(n, max_features)
    if max_pairs is not None:
        n = min(n, max_pairs)
    return n


def _queue_combo_lines(features: list[dict[str, Any]]) -> list[str]:
    """One line per CEFR band: pair counts for that level (generation order)."""
    combo: Counter[tuple[str, str]] = Counter()
    pair_order: list[str] = []
    seen_pairs: set[str] = set()
    extra_cefr: list[str] = []
    for feat in features:
        cefr = str(feat.get("cefr") or "").strip().upper() or "?"
        stem = _pair_stem(feat)
        combo[(cefr, stem)] += 1
        if stem not in seen_pairs:
            seen_pairs.add(stem)
            pair_order.append(stem)
        if cefr not in _CEFR_ORDER and cefr not in extra_cefr:
            extra_cefr.append(cefr)
    lines: list[str] = []
    for cefr in list(CEFR_LEVELS) + extra_cefr:
        parts = [f"{stem} ({combo[(cefr, stem)]})" for stem in pair_order if combo[(cefr, stem)]]
        if parts:
            lines.append(f"{cefr}: {', '.join(parts)}")
    return lines


def _validate_llm_output(llm_data: object) -> Optional[tuple[str, str, str]]:
    if not isinstance(llm_data, dict):
        return None
    desc = llm_data.get("description")
    text = llm_data.get("text")
    feature_title = llm_data.get("feature_title")
    if feature_title is None:
        feature_title = llm_data.get("title")

    if not isinstance(desc, str) or not isinstance(text, str) or not isinstance(feature_title, str):
        return None
    desc = desc.strip()
    text = text.strip()
    feature_title = feature_title.strip()
    if not desc or not text or not feature_title:
        return None
    return desc, text, feature_title


def _parse_cli_pairs(raw: list[str] | None) -> list[str] | None:
    if raw is None:
        return None
    return [parse_grammar_pair_stem(p).stem for p in raw]


def run(
    session: Session,
    *,
    overwrite: bool,
    pairs: list[str] | None,
    native: str | None,
    learning: str | None,
    model_name: str | None = None,
    max_features: int | None = None,
    max_pairs: int | None = None,
) -> None:
    available = list_catalog_pairs(session)
    selected, warnings = filter_catalog_pairs(
        available,
        pairs=pairs,
        native=native,
        learning=learning,
    )
    for msg in warnings:
        logger.warning("%s", msg)

    if not selected:
        print("No matching native–learning pairs with grammar_catalog rows. Nothing to do.", flush=True)
        set_run_summary("No matching pairs")
        return

    selected = rank_pairs_by_busyness(session, selected)
    model_filter = _normalize_model_arg(model_name)

    print(_db_target_line(settings.database_url), flush=True)

    features = _fetch_features(session, pairs=selected, model=model_filter)
    if model_filter is None:
        features = _restrict_to_latest_generation(session, features)
    models_used = sorted({_generation_model(feat.get("model")) for feat in features})
    if model_filter:
        print(f"Using catalog generation: {model_filter}", flush=True)
    else:
        print(
            "Using latest catalog generation per pair: "
            f"{', '.join(models_used) or '(none)'}",
            flush=True,
        )
    if not features:
        print("No grammar_catalog features found (after grouping). Nothing to do.", flush=True)
        set_run_summary("No catalog features")
        return

    candidates = [f for f in features if _is_candidate(f, overwrite=overwrite)]
    already_present = len(features) - len(candidates)
    if not candidates:
        print(
            f"Candidates: 0 missing articles (already present={already_present}). Nothing to do.",
            flush=True,
        )
        set_run_summary(f"0 missing articles (already present={already_present})")
        return

    queue = candidates if max_features is None else candidates[:max_features]
    will_do = _planned_count(len(candidates), max_features, max_pairs)
    extra = f" (already present={already_present})" if already_present else ""
    print(f"Candidates: {len(candidates)} missing articles; will generate {will_do}{extra}", flush=True)
    for line in _queue_combo_lines(candidates[:will_do]):
        print(line, flush=True)

    lang_name_cache: dict[str, str] = {}
    total_generated = 0
    total_failed = 0
    generated_in_run = 0
    did: list[dict[str, Any]] = []

    for feat in queue:
        t_code = feat["learning_language_code"]
        n_code = feat["native_language_code"]
        t_name = _language_name(session, t_code, lang_name_cache)
        n_name = _language_name(session, n_code, lang_name_cache)
        cefr = feat["cefr"]
        step = feat["step"]
        stem = _pair_stem(feat)

        catalog = session.get(GrammarCatalog, feat["id"])
        if catalog is None:
            total_failed += 1
            print(f"ERROR {stem} {cefr} step={step} {feat['name']} catalog row missing", flush=True)
            continue

        if catalog_has_article(catalog) and not overwrite:
            continue

        generation_model = _generation_model(catalog.model or feat.get("model"))

        prompt = f"""Language T (full name): {t_name}
Feature name: {feat['name']}
Feature description: {feat['description']}
CEFR: {cefr}

Instruction:
Write a engaging, exhaustive to the point article about this feature of language T. Write it in language N, for native speakers (so article should be written in language N). Make it concise but exhaustive, max 3 subparts, short titles. Context is an article for a language learning app. Don't use emojis or other typical llm things. Use full sentences and tables (prefer narrow over wide ones, choose phone format) when needed. Refrain from using bullets or block quotes. Use markdown format, the text will be stored in a db. Wrap every language-T word, form, or short example in inline backticks (like `la casa`) so they render as badges; do not mark T with italics or quotation marks. Language N stays as normal prose. Also generate a short 1-2 sentence description, also writtin in language N. Also translate the feature name in language N.

Language N (full name): {n_name}

For output, put this json format:
{{"description": description, "text": article, "feature_title": feature_title}}

Return ONLY valid JSON (no markdown, no code fences, no extra text)."""

        try:
            llm_data, usage = call_gemini_api(
                prompt=prompt,
                system_instruction=None,
                model_name=generation_model,
                temperature=get_gemini_grammar_article_temperature(),
            )
        except Exception as e:
            total_failed += 1
            print(f"ERROR {stem} {cefr} step={step} {feat['name']} Gemini failed: {e}", flush=True)
            continue

        validated = _validate_llm_output(llm_data)
        if validated is None:
            total_failed += 1
            print(f"ERROR {stem} {cefr} step={step} {feat['name']} invalid JSON output", flush=True)
            continue

        desc, text, feature_title = validated

        try:
            catalog.title = feature_title
            catalog.article_description = desc
            catalog.text = text
            catalog.article_model = generation_model
            catalog.article_time_inserted = datetime.utcnow()
            clear_quiz_for_catalog(session, catalog)
            session.commit()
        except Exception as e:
            session.rollback()
            total_failed += 1
            print(f"ERROR {stem} {cefr} step={step} {feat['name']} DB insert failed: {e}", flush=True)
            continue

        total_generated += 1
        generated_in_run += 1
        did.append(feat)
        print(
            f"OK [{generated_in_run}/{will_do}] {stem} {cefr} step={step} {feat['name']} "
            f"tokens={usage.get('total_tokens', 0)} cost=${usage.get('cost_usd', 0):.6f}",
            flush=True,
        )

        if max_pairs is not None and generated_in_run >= max_pairs:
            break

    print(f"Done. generated={total_generated}, failed={total_failed}", flush=True)
    set_run_summary(
        *_queue_combo_lines(did or candidates[:will_do]),
        f"generated={total_generated}, failed={total_failed}",
    )


def run_articles_job(
    *,
    overwrite: bool = False,
    pairs: list[str] | None = None,
    native: str | None = None,
    learning: str | None = None,
    model_name: str | None = None,
    max_features: int | None = None,
    max_pairs: int | None = 50,
) -> int:
    if pairs is not None and len(pairs) == 0:
        print("ERROR: pairs list must be non-empty when provided", file=sys.stderr)
        return 1
    m = _normalize_model_arg(model_name)
    try:
        parsed_pairs = _parse_cli_pairs(pairs)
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
            model_name=m,
            max_features=max_features,
            max_pairs=normalize_max_per_run(max_pairs),
        )
    return 0


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    parser = argparse.ArgumentParser(description="Generate grammar articles via Gemini Pro")
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Replace title/article_description/text on each generated catalog row.",
    )
    parser.add_argument(
        "--pairs",
        nargs="*",
        default=None,
        metavar="NATIVE-LEARNING",
        help="Only generate for these pair stems (default: all catalog pairs).",
    )
    parser.add_argument(
        "--native",
        default=None,
        metavar="CODE",
        help="Only pairs with this native language code.",
    )
    parser.add_argument(
        "--learning",
        default=None,
        metavar="CODE",
        help="Only pairs with this learning language code.",
    )
    parser.add_argument(
        "--model",
        default=None,
        help="Only this catalog generation (default: latest generation per pair).",
    )
    parser.add_argument(
        "--max-features",
        type=int,
        default=None,
        help="Stop after considering N missing-article candidates. Default: all.",
    )
    parser.add_argument(
        "--max",
        "--max-pairs",
        dest="max_pairs",
        type=int,
        default=_DEFAULT_MAX_PER_RUN,
        metavar="N",
        help="Max articles to write this run (default 50; 0 = unlimited).",
    )
    args = parser.parse_args()

    if args.pairs is not None and len(args.pairs) == 0:
        print("ERROR: --pairs requires at least one stem (e.g. --pairs en-it)", file=sys.stderr)
        return 1

    return run_articles_job(
        overwrite=args.overwrite,
        pairs=args.pairs,
        native=args.native,
        learning=args.learning,
        model_name=args.model,
        max_features=args.max_features,
        max_pairs=args.max_pairs,
    )


if __name__ == "__main__":
    raise SystemExit(main())
