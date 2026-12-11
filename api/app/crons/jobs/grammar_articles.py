"""
Generate localized grammar articles onto `grammar_catalog` via the LLM.

Each call uses OPENAI_MODEL; the catalog row keeps its generation label. Default
queue is the latest catalog generation per pair; `--model` filters to one
generation. Temperature still comes from platform Article temperature.

Each grammar_catalog row is already a native–learning pair. For each row that
is missing article text (or with --rerun / --overwrite, see below), the script calls
the LLM once and stores title, article_description and text as the current text
model's version of the article (grammar_article; article_versions.py). Other models'
versions and quizzes are never touched.

Generation order is busiest pair+CEFR first (users at that level or later,
then article reads). Combos with 0 users and 0 reads are skipped.

Run from the api/ directory:
  python -m app.crons.jobs.grammar_articles
  python -m app.crons.runner --job grammar_articles

Options:
  --rerun      Fill rows that lack the current text model's article (the rerun tool for a
               new model): older models' articles stay as the fallback.
  --overwrite  Replace the current text model's article on each row (and that model's quiz).
  --pairs      Only these pair stems (e.g. en-it).
  --native     Only pairs with this native language code.
  --learning   Only pairs with this learning language code.
  --model      Only this catalog generation (default: latest per pair).
  --max        Max articles to write this run (default 50; 0 = unlimited).
"""

from __future__ import annotations

import logging
from typing import Any

from sqlalchemy import func, or_, select
from sqlmodel import Session

from app.core.config import settings
from app.crons.jobs import grammar_job_common as common
from app.crons.lib import db_target_line, language_name
from app.crons.summary import set_run_summary
from app.models.grammar_catalog import (
    GrammarCatalog,
    catalog_has_article,
)
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.services.ai_model_service import current_model
from app.services.grammar_catalog_service.article_generate import (
    ARTICLE_MAX_OUTPUT_TOKENS,
    ArticleGenerationError,
    apply_article_llm_output,
    build_article_prompt,
)
from app.services.grammar_catalog_service.article_versions import version_models
from app.services.grammar_catalog_service.pair import (
    DEFAULT_MAX_PER_RUN,
    GrammarPair,
    filter_catalog_pairs,
    guide_queue_combo_lines,
    list_catalog_pairs,
    rank_guide_queue,
)
from app.services.llm_service import CARD_REASONING, call_llm_json

logger = logging.getLogger(__name__)
_DEFAULT_MAX_PER_RUN = DEFAULT_MAX_PER_RUN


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
                "model": common.generation_model(catalog_model),
                "text": str(text or "").strip(),
                "occurrences": int(occ or 0),
            }
        )
    models = version_models(session, [f["id"] for f in features])
    for feat in features:
        feat["article_models"] = sorted(models.get(feat["id"], {}))

    return features


def _is_candidate(
    feat: dict[str, Any], *, overwrite: bool, rerun: bool = False, model: str | None = None
) -> bool:
    """Missing any article; with ``rerun``, missing ``model``'s (default: the current one)."""
    if overwrite:
        return True
    if rerun:
        return (model or current_model("text")) not in (feat.get("article_models") or [])
    return not bool(str(feat.get("text") or "").strip())


def _queue_combo_lines(features: list[dict[str, Any]], busyness=None) -> list[str]:
    """One line per pair+CEFR combo in generation order."""
    return guide_queue_combo_lines(features, busyness)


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
    rerun: bool = False,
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

    model_filter = common.normalize_model_arg(model_name)

    print(db_target_line(settings.database_url), flush=True)

    features = _fetch_features(session, pairs=selected, model=model_filter)
    if model_filter is None:
        features = common.restrict_to_latest_generation(session, features)
    models_used = sorted({common.generation_model(feat.get("model")) for feat in features})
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

    features, busyness, skipped_empty = rank_guide_queue(session, features)
    if skipped_empty:
        print(
            f"Skipped {skipped_empty} catalog rows in pair+level combos with 0 users and 0 reads",
            flush=True,
        )
    if not features:
        print(
            "No pair+level combos with users or article reads. Nothing to do.",
            flush=True,
        )
        set_run_summary("No demand (0 users and 0 reads)")
        return

    text_model = current_model("text")
    if rerun:
        print(f"Rerun: rows without a {text_model} article", flush=True)
    candidates = [f for f in features if _is_candidate(f, overwrite=overwrite, rerun=rerun, model=text_model)]
    already_present = len(features) - len(candidates)
    if not candidates:
        print(
            f"Candidates: 0 missing articles (already present={already_present}). Nothing to do.",
            flush=True,
        )
        set_run_summary(f"0 missing articles (already present={already_present})")
        return

    queue = candidates if max_features is None else candidates[:max_features]
    will_do = common.planned_count(len(candidates), max_features, max_pairs)
    extra = f" (already present={already_present})" if already_present else ""
    print(f"Candidates: {len(candidates)} missing articles; will generate {will_do}{extra}", flush=True)
    for line in _queue_combo_lines(candidates[:will_do], busyness):
        print(line, flush=True)

    lang_name_cache: dict[str, str] = {}
    total_generated = 0
    total_failed = 0
    generated_in_run = 0
    did: list[dict[str, Any]] = []

    for feat in queue:
        t_code = feat["learning_language_code"]
        n_code = feat["native_language_code"]
        t_name = language_name(session, t_code, lang_name_cache)
        n_name = language_name(session, n_code, lang_name_cache)
        cefr = feat["cefr"]
        step = feat["step"]
        stem = common.pair_stem(feat)

        catalog = session.get(GrammarCatalog, feat["id"])
        if catalog is None:
            total_failed += 1
            print(f"ERROR {stem} {cefr} step={step} {feat['name']} catalog row missing", flush=True)
            continue

        if catalog_has_article(catalog) and not overwrite and not rerun:
            continue

        prompt = build_article_prompt(
            t_name=t_name,
            n_name=n_name,
            feature_name=feat["name"],
            feature_description=feat["description"],
            cefr=cefr,
        )

        try:
            llm_data, usage = call_llm_json(
                prompt=prompt,
                max_output_tokens=ARTICLE_MAX_OUTPUT_TOKENS,
                feature="grammar_article",
                reasoning=CARD_REASONING,
            )
        except Exception as e:
            total_failed += 1
            print(f"ERROR {stem} {cefr} step={step} {feat['name']} LLM failed: {e}", flush=True)
            continue

        try:
            apply_article_llm_output(
                session,
                catalog,
                llm_data,
                usage.get("model_name"),
                clear_quiz=True,
            )
            session.commit()
        except ArticleGenerationError:
            total_failed += 1
            print(f"ERROR {stem} {cefr} step={step} {feat['name']} invalid JSON output", flush=True)
            continue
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
        *_queue_combo_lines(did or candidates[:will_do], busyness),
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
    rerun: bool = False,
) -> int:
    return common.run_job(
        run, overwrite=overwrite, pairs=pairs, native=native, learning=learning, model_name=model_name,
        max_features=max_features, max_pairs=max_pairs, default_max=_DEFAULT_MAX_PER_RUN, rerun=rerun,
    )


def main() -> int:
    return common.main(
        run_articles_job, description="Generate grammar articles via the LLM", thing="articles",
        overwrite_help="Replace the current text model's article (and its quiz) on each catalog row.",
        default_max=_DEFAULT_MAX_PER_RUN,
        rerun_help="Fill rows that lack the current text model's article (older models' articles stay).",
    )


if __name__ == "__main__":
    raise SystemExit(main())
