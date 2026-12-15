"""
Generate grammar-article quizzes onto `grammar_question` via the LLM.

The work list is ``guide_queue`` (the Guides tab's "Generate quizzes" button makes the same, in the
same order). A quiz belongs to one article version (grammar_article; article_versions.py): the
current text model's article when the row has one, else the version a "newest" user reads.
Candidates are rows whose target version has no quiz yet (a null `grammar_article.quiz_weight`),
or every row with an article with --overwrite, only in pair+CEFR combos with users or reads: A1
before A2, missing before an older model's, then the busiest combos, pairs taking turns. So after
grammar_articles adds a new model's articles, this job fills their quizzes; older models' quizzes
and the answers on them stay. One LLM call per article; the model sizes the bank from the text
(0 questions for vague intros, 10+ per dense chapter). Rows are stored on `grammar_question` with
`llm_model` = the version's model; the weight lives on the version (mirrored onto
`grammar_catalog.quiz_weight` for the newest version).

Without --overwrite the generated rows are added to whatever that set already holds, because a
practice top-up can have filled it while `quiz_weight` was still null. --overwrite drops that
set, and the answers recorded on it.

Run from the api/ directory:
  python -m app.crons.jobs.grammar_article_quiz
  python -m app.crons.runner --job grammar_article_quiz

Options:
  --overwrite  When set, replaces questions on each generated catalog row.
  --pairs      Only these pair stems (e.g. en-it).
  --native     Only pairs with this native language code.
  --learning   Only pairs with this learning language code.
  --model      Only this catalog generation (default: latest per pair).
  --max        Max quizzes to write this run (default 20; 0 = unlimited).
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
from app.services.grammar_catalog_service.article_versions import ensure_version, quiz_target
from app.services.grammar_catalog_service.chapters import format_chapters_for_prompt
from app.services.grammar_catalog_service.quiz import (
    QuizValidationError,
    insert_quiz_for_catalog,
    replace_quiz_for_catalog,
    validate_quiz_payload,
)
from app.services.grammar_catalog_service.quiz_prompt import QuestionKinds, build_quiz_prompt
from app.services.llm_service import CARD_REASONING, call_llm_json

logger = logging.getLogger(__name__)
_DEFAULT_MAX_PER_RUN = 20
_MAX_OUTPUT_TOKENS = 16384


def _build_prompt(
    *,
    t_name: str,
    n_name: str,
    feature_name: str,
    feature_description: str,
    cefr: str,
    article_title: str,
    labeled_body: str,
    chapter_count: int,
    question_kinds: QuestionKinds = "both",
) -> str:
    return build_quiz_prompt(
        t_name=t_name,
        n_name=n_name,
        feature_name=feature_name,
        feature_description=feature_description,
        cefr=cefr,
        article_title=article_title,
        labeled_body=labeled_body,
        chapter_count=chapter_count,
        question_kinds=question_kinds,
    )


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
        session, "quiz", thing="quizzes", overwrite=overwrite, pairs=pairs, native=native,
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

    def failed(label: str, message: str) -> None:
        nonlocal total_failed
        total_failed += 1
        ctx.item_done(False)
        print(f"ERROR {label} {message}", flush=True)

    for feat in queue:
        if max_pairs is not None and generated >= max_pairs:
            break
        if ctx.cancelled():
            print("Cancelled.", flush=True)
            break
        cefr, step, stem = feat["cefr"], feat["step"], common.pair_stem(feat)
        label = f"{stem} {cefr} step={step} {feat['name']}"

        catalog = session.get(GrammarCatalog, feat["id"])
        target = quiz_target(feat.get("versions") or {})
        if catalog is None or target is None:
            failed(label, "catalog row or article missing")
            continue
        article = ensure_version(session, catalog, target)
        if article is None:
            failed(label, f"article version {target} missing")
            continue
        article_title = article.title or feat["name"]
        labeled_body, chapter_count = format_chapters_for_prompt(article.text, article_title=article_title)
        prompt = _build_prompt(
            t_name=language_name(session, feat["learning_language_code"], lang_name_cache),
            n_name=language_name(session, feat["native_language_code"], lang_name_cache),
            feature_name=feat["name"],
            feature_description=feat["description"],
            cefr=cefr,
            article_title=article_title,
            labeled_body=labeled_body,
            chapter_count=chapter_count,
            question_kinds="both",
        )

        try:
            llm_data, usage = call_llm_json(
                prompt=prompt,
                max_output_tokens=_MAX_OUTPUT_TOKENS,
                feature="grammar_quiz",
                reasoning=CARD_REASONING,
            )
        except Exception as exc:
            failed(label, f"LLM failed: {exc}")
            continue
        try:
            quiz = validate_quiz_payload(llm_data, chapter_count=chapter_count)
        except QuizValidationError as exc:
            failed(label, f"invalid quiz JSON: {exc}")
            continue
        try:
            if overwrite:
                replace_quiz_for_catalog(session, catalog, quiz, model=article.model)
            else:
                insert_quiz_for_catalog(session, catalog, quiz, model=article.model)
            session.commit()
        except Exception as exc:
            session.rollback()
            failed(label, f"DB insert failed: {exc}")
            continue

        generated += 1
        did.append(feat)
        ctx.item_done(True)
        print(
            f"OK [{generated}/{will_do}] {label} ({article.model}) "
            f"weight={quiz.get('weight')} questions={len(quiz.get('questions') or [])} "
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


def run_quiz_job(
    *,
    overwrite: bool = False,
    pairs: list[str] | None = None,
    native: str | None = None,
    learning: str | None = None,
    model_name: str | None = None,
    max_features: int | None = None,
    max_pairs: int | None = _DEFAULT_MAX_PER_RUN,
) -> int:
    return common.run_job(
        run, overwrite=overwrite, pairs=pairs, native=native, learning=learning, model_name=model_name,
        max_features=max_features, max_pairs=max_pairs, default_max=_DEFAULT_MAX_PER_RUN,
    )


def main() -> int:
    return common.main(
        run_quiz_job, description="Generate grammar article quizzes via the LLM", thing="quizzes",
        overwrite_help="Replace questions on each generated catalog row.", default_max=_DEFAULT_MAX_PER_RUN,
    )


if __name__ == "__main__":
    raise SystemExit(main())
