"""
Generate localized grammar articles from `grammar_catalog` via Gemini.

Model and temperature: admin platform config (`gemini_grammar_article_*`); default model gemini-2.5-pro when unset.

For each grammar_catalog feature (language T), the script:
1) finds native languages N for users with `user.lang_learning == T`
2) for each N (sorted by number of users), calls Gemini to write an article
3) stores the result in `grammar_article` (grammar_catalog_id + language_code=N)

Run from the api/ directory:
  python -m app.crons.jobs.grammar_articles
  python -m app.crons.runner --job grammar_articles

Options:
  --overwrite  When set, replaces existing `grammar_article` rows for each (feature, N) pair.
  --languages  Only generate for these target languages T (grammar_catalog.language_code).
"""

from __future__ import annotations

import argparse
import logging
import sys
from typing import Any, Optional
from urllib.parse import urlparse

from sqlalchemy import delete, func, select
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.language import Language
from app.models.user import User
from app.services.llm_service import call_gemini_api
from app.services.platform_config import (
    get_gemini_grammar_article_model,
    get_gemini_grammar_article_temperature,
)

logger = logging.getLogger(__name__)
_CEFR_ORDER: dict[str, int] = {"A1": 0, "A2": 1, "B1": 2, "B2": 3, "C1": 4, "C2": 5}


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


def _language_codes_with_catalog(session: Session) -> list[str]:
    stmt = select(GrammarCatalog.language_code).distinct()
    rows = session.exec(stmt).scalars().all()
    out: set[str] = set()
    for code in rows:
        if code:
            out.add(str(code).strip().lower())
    return sorted(out)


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
    target_language_codes: list[str],
) -> list[dict[str, Any]]:
    if not target_language_codes:
        return []

    occurrences = func.count(GrammarCatalogLemma.lemma_id)

    stmt = (
        select(
            GrammarCatalog.id,
            GrammarCatalog.name,
            GrammarCatalog.description,
            GrammarCatalog.cefr,
            GrammarCatalog.language_code,
            occurrences.label("occurrences"),
        )
        .select_from(GrammarCatalog)
        .outerjoin(
            GrammarCatalogLemma,
            GrammarCatalogLemma.grammar_catalog_id == GrammarCatalog.id,
        )
        .where(GrammarCatalog.language_code.in_(target_language_codes))
        .group_by(
            GrammarCatalog.id,
            GrammarCatalog.name,
            GrammarCatalog.description,
            GrammarCatalog.cefr,
            GrammarCatalog.language_code,
        )
    )

    rows = list(session.exec(stmt).all())
    features: list[dict[str, Any]] = []
    for row in rows:
        fid, name, desc, cefr, lang_code, occ = row
        features.append(
            {
                "id": int(fid),
                "name": str(name or "").strip(),
                "description": str(desc or "").strip(),
                "cefr": str(cefr or "").strip(),
                "language_code": str(lang_code or "").strip().lower(),
                "occurrences": int(occ or 0),
            }
        )

    def sort_key(f: dict[str, Any]) -> tuple[int, int]:
        return (-f["occurrences"], _CEFR_ORDER.get(f["cefr"], 99))

    features.sort(key=sort_key)
    return features


def _native_language_distribution(session: Session, *, target_language_code: str) -> list[tuple[str, int]]:
    stmt = (
        select(User.lang_native, func.count().label("native_count"))
        .where(User.lang_learning == target_language_code)
        .group_by(User.lang_native)
    )
    rows = list(session.exec(stmt).all())
    out: list[tuple[str, int]] = []
    for native_code, count in rows:
        n_code = str(native_code or "").strip().lower()
        if not n_code:
            continue
        out.append((n_code, int(count or 0)))
    out.sort(key=lambda x: -x[1])
    return out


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


def run(
    session: Session,
    *,
    overwrite: bool,
    language_filter: set[str] | None,
    model_name: str,
    max_features: int | None = None,
    max_pairs: int | None = None,
) -> None:
    catalog_codes = _language_codes_with_catalog(session)
    if language_filter is not None:
        target_codes = sorted(set(catalog_codes) & language_filter)
        missing = language_filter - set(catalog_codes)
        for c in sorted(missing):
            logger.warning("language %r has no grammar_catalog rows; skipping", c)
    else:
        target_codes = catalog_codes

    if not target_codes:
        print("No matching target languages with grammar_catalog rows. Nothing to do.", flush=True)
        return

    print(f"Using model: {model_name}", flush=True)
    print(_db_target_line(settings.database_url), flush=True)
    print(
        f"Target languages with grammar_catalog: {', '.join(target_codes)} ({len(target_codes)})",
        flush=True,
    )

    features = _fetch_features(session, target_language_codes=target_codes)
    if not features:
        print("No grammar_catalog features found (after grouping). Nothing to do.", flush=True)
        return

    print(f"Features to process: {len(features)}", flush=True)
    print("", flush=True)

    lang_name_cache: dict[str, str] = {}
    native_dist_cache: dict[str, list[tuple[str, int]]] = {}

    total_generated = 0
    total_skipped = 0
    total_failed = 0

    generated_in_run = 0
    stop_everything = False

    for idx, feat in enumerate(features, start=1):
        if max_features is not None and idx > max_features:
            break

        t_code = feat["language_code"]
        t_name = _language_name(session, t_code, lang_name_cache)

        occurrences = feat["occurrences"]
        cefr = feat["cefr"]

        print(
            f"── [{idx}/{len(features)}] Feature id={feat['id']} | {feat['name']!r} "
            f"| T={t_code} ({t_name}) | occurrences={occurrences} | CEFR={cefr} ──",
            flush=True,
        )

        if t_code not in native_dist_cache:
            native_dist_cache[t_code] = _native_language_distribution(
                session, target_language_code=t_code
            )

        native_dist = native_dist_cache[t_code]
        if not native_dist:
            print("  No users found for this target language; skipping feature.", flush=True)
            continue

        native_codes = [n_code for n_code, _ in native_dist]

        existing_native_codes: set[str] = set()
        if overwrite:
            session.exec(
                delete(GrammarArticle).where(
                    GrammarArticle.grammar_catalog_id == feat["id"],
                    GrammarArticle.language_code.in_(native_codes),
                )
            )
            session.commit()
        else:
            stmt = select(GrammarArticle.language_code).where(
                GrammarArticle.grammar_catalog_id == feat["id"],
                GrammarArticle.language_code.in_(native_codes),
            )
            existing_native_codes = set(
                [str(code).strip().lower() for code in session.exec(stmt).scalars().all() if code]
            )

        for n_code, user_count in native_dist:
            n_name = _language_name(session, n_code, lang_name_cache)

            if stop_everything:
                break

            if not overwrite and n_code in existing_native_codes:
                total_skipped += 1
                print(
                    f"  N={n_code} ({n_name}) users={user_count} | SKIP (already exists)",
                    flush=True,
                )
                continue

            system_input = None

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
                    system_instruction=system_input,
                    model_name=model_name,
                    temperature=get_gemini_grammar_article_temperature(),
                )
            except Exception as e:
                total_failed += 1
                print(
                    f"  N={n_code} ({n_name}) users={user_count} | ERROR Gemini failed: {e}",
                    flush=True,
                )
                continue

            validated = _validate_llm_output(llm_data)
            if validated is None:
                total_failed += 1
                print(
                    f"  N={n_code} ({n_name}) users={user_count} | ERROR invalid JSON output",
                    flush=True,
                )
                continue

            desc, text, feature_title = validated

            try:
                session.add(
                    GrammarArticle(
                        grammar_catalog_id=feat["id"],
                        language_code=n_code,
                        description=desc,
                        text=text,
                        title=feature_title,
                    )
                )
                session.commit()
            except Exception as e:
                session.rollback()
                total_failed += 1
                print(
                    f"  N={n_code} ({n_name}) users={user_count} | ERROR DB insert failed: {e}",
                    flush=True,
                )
                continue

            total_generated += 1
            generated_in_run += 1
            print(
                f"  N={n_code} ({n_name}) users={user_count} | OK generated | "
                f"tokens={usage.get('total_tokens', 0)} cost=${usage.get('cost_usd', 0):.6f}",
                flush=True,
            )

            if max_pairs is not None and generated_in_run >= max_pairs:
                stop_everything = True
                break

        print("", flush=True)
        if stop_everything:
            break

    print(
        "Done. "
        f"generated={total_generated}, skipped={total_skipped}, failed={total_failed}",
        flush=True,
    )


def run_articles_job(
    *,
    overwrite: bool = False,
    languages: list[str] | None = None,
    model_name: str | None = None,
    max_features: int | None = None,
    max_pairs: int | None = None,
) -> int:
    if languages is not None and len(languages) == 0:
        print("ERROR: languages list must be non-empty when provided", file=sys.stderr)
        return 1
    m = model_name
    if m is None or not str(m).strip():
        m = get_gemini_grammar_article_model()
    filter_set: set[str] | None = None
    if languages is not None:
        filter_set = {c.lower() for c in languages}
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    with Session(engine) as session:
        run(
            session,
            overwrite=overwrite,
            language_filter=filter_set,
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
        help="Replace existing grammar_article rows for each generated (feature, native language) pair.",
    )
    parser.add_argument(
        "--languages",
        nargs="*",
        default=None,
        metavar="CODE",
        help="Only generate for these target languages T (grammar_catalog.language_code). Default: all languages with catalog rows.",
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

    if args.languages is not None and len(args.languages) == 0:
        print("ERROR: --languages requires at least one code (e.g. --languages en it)", file=sys.stderr)
        return 1

    return run_articles_job(
        overwrite=args.overwrite,
        languages=args.languages,
        model_name=get_gemini_grammar_article_model(),
        max_features=args.max_features,
        max_pairs=args.max_pairs,
    )


if __name__ == "__main__":
    raise SystemExit(main())
