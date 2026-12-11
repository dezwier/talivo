"""
Generate grammar-article quizzes onto `grammar_question` via the LLM.

Each call uses OPENAI_MODEL; the catalog row keeps its generation label. Default
queue is the latest catalog generation per pair; `--model` filters to one
generation. Temperature still comes from platform Article temperature.

A quiz belongs to one article version (grammar_article; article_versions.py): the
current text model's article when the row has one, else the version a "newest" user
reads. Candidates are catalog rows whose target version has no quiz yet (a null
`grammar_article.quiz_weight`), or every row with an article with --overwrite. So after
grammar_articles --rerun adds a new model's articles, this job fills their quizzes;
older models' quizzes and the answers on them stay. One LLM call per article;
the model sizes the bank from the text (0 questions for vague intros,
10+ per dense chapter). Rows are stored on `grammar_question` with `llm_model` = the
version's model; the weight lives on the version (mirrored onto
`grammar_catalog.quiz_weight` for the newest version).

Without --overwrite the generated rows are added to whatever that set already
holds, because a practice top-up can have filled it while `quiz_weight` was
still null. --overwrite drops that set, and the answers recorded on it.

Generation order is busiest pair+CEFR first (users at that level or later,
then article reads). Combos with 0 users and 0 reads are skipped.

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
from typing import Any

from sqlalchemy import or_, select
from sqlmodel import Session

from app.core.config import settings
from app.crons.jobs import grammar_job_common as common
from app.crons.lib import db_target_line, language_name
from app.crons.summary import set_run_summary
from app.models.grammar_catalog import (
    GrammarCatalog,
    catalog_has_article,
)
from app.services.grammar_catalog_service.article_versions import (
    ensure_version,
    quiz_target,
    version_models,
)
from app.services.grammar_catalog_service.chapters import format_chapters_for_prompt
from app.services.grammar_catalog_service.pair import (
    GrammarPair,
    filter_catalog_pairs,
    guide_queue_combo_lines,
    list_catalog_pairs,
    rank_guide_queue,
)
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
    stmt = select(
        GrammarCatalog.id,
        GrammarCatalog.name,
        GrammarCatalog.description,
        GrammarCatalog.cefr,
        GrammarCatalog.step,
        GrammarCatalog.native_language_code,
        GrammarCatalog.learning_language_code,
        GrammarCatalog.model,
        GrammarCatalog.title,
        GrammarCatalog.text,
        GrammarCatalog.quiz_weight,
    ).where(or_(*pair_filters))
    if model:
        stmt = stmt.where(GrammarCatalog.model == model)
    rows = list(session.exec(stmt).all())
    features: list[dict[str, Any]] = []
    for row in rows:
        (
            fid,
            name,
            desc,
            cefr,
            step,
            native,
            learning,
            catalog_model,
            title,
            text,
            quiz_weight,
        ) = row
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
                "title": str(title or "").strip(),
                "text": str(text or "").strip(),
                "has_quiz": quiz_weight is not None,
            }
        )
    models = version_models(session, [f["id"] for f in features])
    for feat in features:
        versions = models.get(feat["id"], {})
        feat["quiz_model"] = quiz_target(versions)
        if feat["quiz_model"] is not None:
            feat["has_quiz"] = versions[feat["quiz_model"]]

    return features


def _is_candidate(feat: dict[str, Any], *, overwrite: bool) -> bool:
    if not str(feat.get("text") or "").strip():
        return False
    if overwrite:
        return True
    return not bool(feat.get("has_quiz"))


def _queue_stats(
    features: list[dict[str, Any]], *, overwrite: bool
) -> tuple[list[dict[str, Any]], int, int]:
    """Split catalog rows into quiz candidates vs already-quizzed vs no article."""
    candidates: list[dict[str, Any]] = []
    already_present = 0
    no_article = 0
    for feat in features:
        if not str(feat.get("text") or "").strip():
            no_article += 1
            continue
        if feat.get("has_quiz") and not overwrite:
            already_present += 1
            continue
        candidates.append(feat)
    return candidates, already_present, no_article


def _queue_extra(*, already_present: int, no_article: int) -> str:
    parts: list[str] = []
    if already_present:
        parts.append(f"already present={already_present}")
    if no_article:
        parts.append(f"no article={no_article}")
    return f" ({', '.join(parts)})" if parts else ""


def _queue_combo_lines(features: list[dict[str, Any]], busyness=None) -> list[str]:
    """One line per pair+CEFR combo in generation order."""
    return guide_queue_combo_lines(features, busyness)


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
        print(
            "No matching native–learning pairs with grammar_catalog rows. Nothing to do.",
            flush=True,
        )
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
        print("No grammar_catalog features found. Nothing to do.", flush=True)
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

    candidates, already_present, no_article = _queue_stats(
        features, overwrite=overwrite
    )
    extra = _queue_extra(already_present=already_present, no_article=no_article)
    if not candidates:
        print(
            f"Candidates: 0 missing quizzes{extra}. Nothing to do.",
            flush=True,
        )
        set_run_summary(f"0 missing quizzes{extra}".strip())
        return

    queue = candidates if max_features is None else candidates[:max_features]
    will_do = common.planned_count(len(candidates), max_features, max_pairs)
    print(
        f"Candidates: {len(candidates)} missing quizzes; will generate {will_do}{extra}",
        flush=True,
    )
    for line in _queue_combo_lines(candidates[:will_do], busyness):
        print(line, flush=True)

    lang_name_cache: dict[str, str] = {}
    total_generated = 0
    total_failed = 0
    generated_in_run = 0
    did: list[dict[str, Any]] = []

    for feat in queue:
        if max_pairs is not None and generated_in_run >= max_pairs:
            break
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
            print(
                f"ERROR {stem} {cefr} step={step} {feat['name']} catalog row missing",
                flush=True,
            )
            continue

        if not catalog_has_article(catalog) or not feat.get("quiz_model"):
            continue
        article = ensure_version(session, catalog, feat["quiz_model"])
        if article is None or (article.quiz_weight is not None and not overwrite):
            continue
        article_title = article.title or feat["name"]
        labeled_body, chapter_count = format_chapters_for_prompt(
            article.text,
            article_title=article_title,
        )

        prompt = _build_prompt(
            t_name=t_name,
            n_name=n_name,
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
            total_failed += 1
            print(
                f"ERROR {stem} {cefr} step={step} {feat['name']} LLM failed: {exc}",
                flush=True,
            )
            continue

        try:
            quiz = validate_quiz_payload(llm_data, chapter_count=chapter_count)
        except QuizValidationError as exc:
            total_failed += 1
            print(
                f"ERROR {stem} {cefr} step={step} {feat['name']} invalid quiz JSON: {exc}",
                flush=True,
            )
            continue

        try:
            if overwrite:
                replace_quiz_for_catalog(session, catalog, quiz, model=article.model)
            else:
                insert_quiz_for_catalog(session, catalog, quiz, model=article.model)
            session.commit()
        except Exception as exc:
            session.rollback()
            total_failed += 1
            print(
                f"ERROR {stem} {cefr} step={step} {feat['name']} DB insert failed: {exc}",
                flush=True,
            )
            continue

        total_generated += 1
        generated_in_run += 1
        did.append(feat)
        n_questions = len(quiz.get("questions") or [])
        print(
            f"OK [{generated_in_run}/{will_do}] {stem} {cefr} step={step} {feat['name']} ({article.model}) "
            f"weight={quiz.get('weight')} questions={n_questions} "
            f"tokens={usage.get('total_tokens', 0)} cost=${usage.get('cost_usd', 0):.6f}",
            flush=True,
        )

    print(f"Done. generated={total_generated}, failed={total_failed}", flush=True)
    set_run_summary(
        *_queue_combo_lines(did or candidates[:will_do], busyness),
        f"generated={total_generated}, failed={total_failed}",
    )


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
