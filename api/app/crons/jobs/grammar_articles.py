"""
Generate localized grammar articles (lessons) via the LLM, as the current text model's version.

The work list is ``guide_queue`` (the Guides tab's "Generate lessons" button makes the same, in the
same order): catalog rows of each pair's latest generation without the current text model's
article, only in pair+CEFR combos with users or reads; A1 before A2, missing before an older
model's, then the busiest combos, pairs taking turns. One LLM call per row stores title,
article_description and text as that model's version (grammar_article; article_versions.py).
Other models' versions and quizzes stay: they are what users read until the new one is there.

Run from the api/ directory:
  python -m app.crons.jobs.grammar_articles
  python -m app.crons.runner --job grammar_articles

Options:
  --overwrite  Also rewrite rows that have the current text model's article (and drop that quiz).
  --pairs      Only these pair stems (e.g. en-it).
  --native     Only pairs with this native language code.
  --learning   Only pairs with this learning language code.
  --model      Only this catalog generation (default: latest per pair).
  --max        Max articles to write this run (default 50; 0 = unlimited).
"""

from __future__ import annotations

import logging
from typing import Any, Callable

from sqlmodel import Session

from app.crons.jobs import grammar_job_common as common
from app.crons.lib import language_name
from app.crons.prefill_controls import PrefillRunContext
from app.crons.summary import set_run_summary
from app.models.grammar_catalog import GrammarCatalog
from app.services.grammar_catalog_service.article_generate import (
    ARTICLE_MAX_OUTPUT_TOKENS,
    ArticleGenerationError,
    apply_article_llm_output,
    build_article_prompt,
)
from app.services.grammar_catalog_service.course_context import course_context
from app.services.grammar_catalog_service.pair import DEFAULT_MAX_PER_RUN
from app.services.llm_service import CARD_REASONING, call_llm_json

logger = logging.getLogger(__name__)
_DEFAULT_MAX_PER_RUN = DEFAULT_MAX_PER_RUN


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
    catalog_ids: list[int] | None = None,
    ctx: PrefillRunContext | None = None,
) -> None:
    ctx = ctx or PrefillRunContext()
    work = common.prepare_queue(
        session, "lesson", thing="articles", overwrite=overwrite, pairs=pairs, native=native,
        learning=learning, model_name=model_name, catalog_ids=catalog_ids,
    )
    if work is None:
        return
    candidates = work.candidates
    queue = candidates if max_features is None else candidates[:max_features]
    will_do = common.planned_count(len(candidates), max_features, max_pairs)
    print(f"Will generate {will_do}", flush=True)
    for line in common.combo_lines(candidates[:will_do], work):
        print(line, flush=True)

    lang_name_cache: dict[str, str] = {}
    total_failed = 0
    generated = 0
    did: list[dict[str, Any]] = []

    for feat in queue:
        if max_pairs is not None and generated >= max_pairs:
            break
        if ctx.cancelled():
            print("Cancelled.", flush=True)
            break
        cefr, step, stem = feat["cefr"], feat["step"], common.pair_stem(feat)
        label = f"{stem} {cefr} step={step} {feat['name']}"
        catalog = session.get(GrammarCatalog, feat["id"])
        if catalog is None:
            total_failed += 1
            ctx.item_done(False)
            print(f"ERROR {label} catalog row missing", flush=True)
            continue

        prompt = build_article_prompt(
            t_name=language_name(session, feat["learning_language_code"], lang_name_cache),
            n_name=language_name(session, feat["native_language_code"], lang_name_cache),
            feature_name=feat["name"],
            feature_description=feat["description"],
            cefr=cefr,
            example=str(catalog.example or ""),
            context=course_context(session, catalog),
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
            ctx.item_done(False)
            print(f"ERROR {label} LLM failed: {e}", flush=True)
            continue

        try:
            apply_article_llm_output(session, catalog, llm_data, usage.get("model_name"), clear_quiz=True)
            session.commit()
        except ArticleGenerationError:
            session.rollback()
            total_failed += 1
            ctx.item_done(False)
            print(f"ERROR {label} invalid JSON output", flush=True)
            continue
        except Exception as e:
            session.rollback()
            total_failed += 1
            ctx.item_done(False)
            print(f"ERROR {label} DB insert failed: {e}", flush=True)
            continue

        generated += 1
        did.append(feat)
        ctx.item_done(True)
        print(
            f"OK [{generated}/{will_do}] {label} "
            f"tokens={usage.get('total_tokens', 0)} cost=${usage.get('cost_usd', 0):.6f}",
            flush=True,
        )

    print(f"Done. generated={generated}, failed={total_failed}", flush=True)
    set_run_summary(
        *common.combo_lines(did or candidates[:will_do], work),
        f"generated={generated}, failed={total_failed}",
    )


def run_items_job(
    items: list[int],
    *,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    on_item: Callable[[bool], None] | None = None,
) -> int:
    """An admin run (the Guides tab's button): exactly these catalog ids, in order."""
    ctx = PrefillRunContext(should_cancel=should_cancel, log_line=log_line, on_item=on_item)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    with Session(common.engine) as session:
        run(
            session, overwrite=False, pairs=None, native=None, learning=None,
            max_pairs=len(items), catalog_ids=[int(i) for i in items], ctx=ctx,
        )
    return 0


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
    return common.run_job(
        run, overwrite=overwrite, pairs=pairs, native=native, learning=learning, model_name=model_name,
        max_features=max_features, max_pairs=max_pairs, default_max=_DEFAULT_MAX_PER_RUN,
    )


def main() -> int:
    return common.main(
        run_articles_job, description="Generate grammar articles via the LLM", thing="articles",
        overwrite_help="Also rewrite the current text model's article (and drop its quiz) on each row.",
        default_max=_DEFAULT_MAX_PER_RUN,
    )


if __name__ == "__main__":
    raise SystemExit(main())
