"""
Generate localized grammar articles onto `grammar_catalog` via Gemini.

Model and temperature: platform config Article model / Article temperature; empty model → gemini-2.5-pro.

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
"""

from __future__ import annotations

import argparse
import logging
import sys
from typing import Any, Optional
from urllib.parse import urlparse

from sqlalchemy import func, or_, select
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.models.grammar_catalog import GrammarCatalog, catalog_has_article
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.language import Language
from app.services.grammar_catalog_service.pair import (
    GrammarPair,
    filter_catalog_pairs,
    list_catalog_pairs,
    parse_grammar_pair_stem,
    rank_pairs_by_busyness,
)
from app.services.llm_service import call_gemini_api
from app.services.platform_config import (
    get_gemini_grammar_article_model,
    get_gemini_grammar_article_temperature,
)

logger = logging.getLogger(__name__)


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


def _fetch_features(
    session: Session,
    *,
    pairs: list[GrammarPair],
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
        )
    )

    rows = list(session.exec(stmt).all())
    features: list[dict[str, Any]] = []
    for row in rows:
        fid, name, desc, cefr, step, native, learning, text, occ = row
        features.append(
            {
                "id": int(fid),
                "name": str(name or "").strip(),
                "description": str(desc or "").strip(),
                "cefr": str(cefr or "").strip(),
                "step": int(step) if step is not None else None,
                "native_language_code": str(native or "").strip().lower(),
                "learning_language_code": str(learning or "").strip().lower(),
                "text": str(text or "").strip(),
                "occurrences": int(occ or 0),
            }
        )

    pair_order = {p.stem: i for i, p in enumerate(pairs)}

    def sort_key(f: dict[str, Any]) -> tuple[int, int, int, str]:
        stem = f"{f['native_language_code']}-{f['learning_language_code']}"
        step = f["step"]
        # Within a pair: lower curriculum step first; missing step last.
        has_step = 0 if step is None else 1
        return (pair_order.get(stem, 10**9), -has_step, step or 0, f["name"])

    features.sort(key=sort_key)
    return features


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
    model_name: str,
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
        return

    selected = rank_pairs_by_busyness(session, selected)

    print(f"Using model: {model_name}", flush=True)
    print(_db_target_line(settings.database_url), flush=True)
    print(
        f"Catalog pairs: {', '.join(p.stem for p in selected)} ({len(selected)})",
        flush=True,
    )

    features = _fetch_features(session, pairs=selected)
    if not features:
        print("No grammar_catalog features found (after grouping). Nothing to do.", flush=True)
        return

    print(f"Features to process: {len(features)}", flush=True)
    print("", flush=True)

    lang_name_cache: dict[str, str] = {}

    total_generated = 0
    total_skipped = 0
    total_failed = 0
    generated_in_run = 0

    for idx, feat in enumerate(features, start=1):
        if max_features is not None and idx > max_features:
            break

        t_code = feat["learning_language_code"]
        n_code = feat["native_language_code"]
        t_name = _language_name(session, t_code, lang_name_cache)
        n_name = _language_name(session, n_code, lang_name_cache)
        cefr = feat["cefr"]
        step = feat["step"]
        occurrences = feat["occurrences"]

        print(
            f"── [{idx}/{len(features)}] Feature id={feat['id']} | {feat['name']!r} "
            f"| pair={n_code}-{t_code} (N={n_name}, T={t_name}) "
            f"| step={step} | occurrences={occurrences} | CEFR={cefr} ──",
            flush=True,
        )

        catalog = session.get(GrammarCatalog, feat["id"])
        if catalog is None:
            total_failed += 1
            print("  ERROR catalog row missing", flush=True)
            print("", flush=True)
            continue

        has_article = catalog_has_article(catalog)
        if overwrite:
            has_article = False

        if has_article:
            total_skipped += 1
            print("  SKIP (already exists)", flush=True)
            print("", flush=True)
            continue

        prompt = f"""Language T (full name): {t_name}
Feature name: {feat['name']}
Feature description: {feat['description']}
CEFR: {cefr}

Instruction:
Write a engaging, exhaustive to the point article about this feature of language T. Write it in language N, for native speakers (so article should be written in language N). Make it concise but exhaustive, max 3 subparts, short titles. Context is an article for a language learning app. Don't use emojis or other typical llm things. Use full sentences and tables (prefer narrow over wide ones, choose phone format) when needed. Refrain from using bullets or block quotes. Use markdown format, the text will be stored in a db. Also generate a short 1-2 sentence description, also writtin in language N. Also translate the feature name in language N.

Language N (full name): {n_name}

For output, put this json format:
{{"description": description, "text": article, "feature_title": feature_title}}

Return ONLY valid JSON (no markdown, no code fences, no extra text)."""

        try:
            llm_data, usage = call_gemini_api(
                prompt=prompt,
                system_instruction=None,
                model_name=model_name,
                temperature=get_gemini_grammar_article_temperature(),
            )
        except Exception as e:
            total_failed += 1
            print(f"  ERROR Gemini failed: {e}", flush=True)
            print("", flush=True)
            continue

        validated = _validate_llm_output(llm_data)
        if validated is None:
            total_failed += 1
            print("  ERROR invalid JSON output", flush=True)
            print("", flush=True)
            continue

        desc, text, feature_title = validated

        try:
            catalog.title = feature_title
            catalog.article_description = desc
            catalog.text = text
            session.add(catalog)
            session.commit()
        except Exception as e:
            session.rollback()
            total_failed += 1
            print(f"  ERROR DB insert failed: {e}", flush=True)
            print("", flush=True)
            continue

        total_generated += 1
        generated_in_run += 1
        print(
            f"  OK generated | tokens={usage.get('total_tokens', 0)} "
            f"cost=${usage.get('cost_usd', 0):.6f}",
            flush=True,
        )
        print("", flush=True)

        if max_pairs is not None and generated_in_run >= max_pairs:
            break

    print(
        "Done. "
        f"generated={total_generated}, skipped={total_skipped}, failed={total_failed}",
        flush=True,
    )


def run_articles_job(
    *,
    overwrite: bool = False,
    pairs: list[str] | None = None,
    native: str | None = None,
    learning: str | None = None,
    model_name: str | None = None,
    max_features: int | None = None,
    max_pairs: int | None = None,
) -> int:
    if pairs is not None and len(pairs) == 0:
        print("ERROR: pairs list must be non-empty when provided", file=sys.stderr)
        return 1
    m = model_name
    if m is None or not str(m).strip():
        m = get_gemini_grammar_article_model()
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
            max_pairs=max_pairs,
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
        "--max-features",
        type=int,
        default=None,
        help="Stop after processing N features (for validation/testing). Default: all.",
    )
    parser.add_argument(
        "--max-pairs",
        type=int,
        default=None,
        help="Stop after generating N articles total (for validation/testing). Default: unlimited.",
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
        model_name=get_gemini_grammar_article_model(),
        max_features=args.max_features,
        max_pairs=args.max_pairs,
    )


if __name__ == "__main__":
    raise SystemExit(main())
