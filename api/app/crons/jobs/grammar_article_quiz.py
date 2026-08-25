"""
Generate grammar-article quizzes onto `grammar_question` via Gemini.

Each call uses the same Gemini model that generated that catalog row. Default
queue is the latest catalog generation per pair; `--model` filters to one
generation. Temperature still comes from platform Article temperature.

Candidates are catalog rows that already have article text and a null
`quiz_weight` (or every row with --overwrite). One Gemini call per article;
the model sizes the bank from the text (0 questions for vague intros,
10+ per dense chapter). Rows are stored on `grammar_question`; article-level
weight lives on `grammar_catalog.quiz_weight`.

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

import argparse
import logging
import sys
from collections import Counter
from typing import Any
from urllib.parse import urlparse

from sqlalchemy import or_, select
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.models.grammar_catalog import (
    DEFAULT_GRAMMAR_GENERATION_MODEL,
    GrammarCatalog,
    catalog_has_article,
)
from app.models.language import Language
from app.services.grammar_catalog_service.catalog_version import (
    latest_catalog_model_for_pair,
)
from app.services.grammar_catalog_service.chapters import split_grammar_article_chapters
from app.services.grammar_catalog_service.pair import (
    GrammarPair,
    filter_catalog_pairs,
    list_catalog_pairs,
    normalize_max_per_run,
    parse_grammar_pair_stem,
    rank_pairs_by_busyness,
)
from app.services.grammar_catalog_service.quiz import (
    QuizValidationError,
    replace_quiz_for_catalog,
    validate_quiz_payload,
)
from app.services.grammar_catalog_service.yaml_io import CEFR_LEVELS
from app.services.llm_service import call_gemini_api
from app.services.platform_config import get_gemini_grammar_article_temperature
from app.services.scheduled_cron_run_service import set_run_summary

logger = logging.getLogger(__name__)
_CEFR_ORDER = {level: i for i, level in enumerate(CEFR_LEVELS)}
_DEFAULT_MAX_PER_RUN = 20
_MAX_OUTPUT_TOKENS = 16384


def _db_target_line(database_url: str) -> str:
    if not database_url.strip():
        return "DATABASE_URL is empty — set it to your Railway Postgres URL (e.g. in api/.env)."
    if database_url.strip().lower().startswith("sqlite"):
        return f"SQLite: {database_url[:60]}{'…' if len(database_url) > 60 else ''}"
    try:
        normalized = database_url.replace("postgresql+asyncpg://", "postgresql://")
        parsed = urlparse(normalized)
        host = parsed.hostname or "?"
        name = (parsed.path or "").lstrip("/") or "?"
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
                "model": _generation_model(catalog_model),
                "title": str(title or "").strip(),
                "text": str(text or "").strip(),
                "has_quiz": quiz_weight is not None,
            }
        )

    pair_order = {p.stem: i for i, p in enumerate(pairs)}

    def sort_key(feat: dict[str, Any]) -> tuple[int, int, int, int, str]:
        stem = f"{feat['native_language_code']}-{feat['learning_language_code']}"
        step = feat["step"]
        has_step = 0 if step is None else 1
        return (
            _CEFR_ORDER.get(str(feat["cefr"] or "").strip().upper(), 99),
            pair_order.get(stem, 10**9),
            -has_step,
            step or 0,
            feat["name"],
        )

    features.sort(key=sort_key)
    return features


def _pair_stem(feat: dict[str, Any]) -> str:
    return f"{feat['native_language_code']}-{feat['learning_language_code']}"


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
        parts = [
            f"{stem} ({combo[(cefr, stem)]})"
            for stem in pair_order
            if combo[(cefr, stem)]
        ]
        if parts:
            lines.append(f"{cefr}: {', '.join(parts)}")
    return lines


def _planned_count(
    candidate_count: int, max_features: int | None, max_pairs: int | None
) -> int:
    n = candidate_count
    if max_features is not None:
        n = min(n, max_features)
    if max_pairs is not None:
        n = min(n, max_pairs)
    return n


def _format_chapters_for_prompt(
    text: str,
    *,
    article_title: str,
) -> tuple[str, int]:
    split = split_grammar_article_chapters(text, article_title=article_title)
    parts: list[str] = []
    if split.preamble.strip():
        parts.append(f"Chapter 0 (intro/preamble):\n{split.preamble.strip()}")
    for i, chapter in enumerate(split.chapters, start=1):
        parts.append(f"Chapter {i}:\n{chapter.strip()}")
    body = "\n\n".join(parts) if parts else text.strip()
    return body, len(split.chapters)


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
) -> str:
    last_chapter = chapter_count or 0
    return f"""Language T (full name): {t_name}
Language N (full name): {n_name}
Feature name: {feature_name}
Feature description: {feature_description}
CEFR (hint only): {cefr}
Article title: {article_title}

The article is already split into chapters. Chapter 0 is the intro/preamble (may be empty).
Chapters 1–{last_chapter} are the body sections. Use these chapter numbers in every question.

Labeled article:
{labeled_body}

Instruction:
Write a quiz question bank for this article, for native speakers of language N who are learning language T.

Judge testability from the ACTUAL TEXT, not from CEFR alone:
- Vague overviews, "coming next", cultural intros, or untestable waffle → weight "none" and questions [].
- A thin chapter that states one small fact → 0–3 questions for that chapter.
- A medium chapter with a few rules → 4–8 questions for that chapter.
- A dense chapter (paradigms, contrasts, tables, many forms) → 10–15 questions for that chapter.
Never pad. Never write 12 paraphrases of one rule. Cover distinct claims.
Cap 15 questions per chapter and 40 for the whole article.

Question types (pick the type that fits the claim):
- "mcq": four choices, one correct_id. Use for contrasts, correct sentence, error spotting.
- "match": 3–4 pairs {{left, right}}. left = T form, right = N gloss/use. Use for form↔use tables.
- "order": 3–6 tokens and correct (a permutation of tokens). Use only for sequence/word order.
Mix types across a heavy chapter.

Every question must be a standalone grammar item. The bank is reused later in spaced repetition with no article on screen. Test the rule the chapter taught; write the claim into the prompt itself (form, meaning, contrast, or word order). Never treat this reading as the subject of the question.
- Prompts and explain in language N.
- Examples, tokens, and T forms in language T.
- Forbidden in prompt, choices, and explain: referring to this reading ("this article", "the text", "this chapter", "this section", "this lesson", "as you just read", "according to the article", "what does the article say"). "Article" is fine when it means a grammatical article (il, the, un).
- Bad: "What does the article say about the feminine singular?"
- Good: "Which Italian article is feminine singular?"

JSON shape:
{{
  "weight": "none" | "light" | "standard" | "heavy",
  "questions": [
    {{
      "id": "stable-slug",
      "chapter": 0,
      "type": "mcq",
      "prompt": "...",
      "explain": "one or two sentences, standalone",
      "choices": [{{"id": "a", "text": "..."}}, {{"id": "b", "text": "..."}}, {{"id": "c", "text": "..."}}, {{"id": "d", "text": "..."}}],
      "correct_id": "a"
    }},
    {{
      "id": "another-slug",
      "chapter": 1,
      "type": "match",
      "prompt": "...",
      "explain": "...",
      "pairs": [{{"left": "T form", "right": "N gloss"}}, {{"left": "...", "right": "..."}}, {{"left": "...", "right": "..."}}]
    }},
    {{
      "id": "order-slug",
      "chapter": 2,
      "type": "order",
      "prompt": "...",
      "explain": "...",
      "tokens": ["une", "voiture", "rouge"],
      "correct": ["une", "voiture", "rouge"]
    }}
  ]
}}

Return ONLY valid JSON (no markdown, no code fences, no extra text)."""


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
        print(
            "No matching native–learning pairs with grammar_catalog rows. Nothing to do.",
            flush=True,
        )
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
        print("No grammar_catalog features found. Nothing to do.", flush=True)
        set_run_summary("No catalog features")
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
    will_do = _planned_count(len(candidates), max_features, max_pairs)
    print(
        f"Candidates: {len(candidates)} missing quizzes; will generate {will_do}{extra}",
        flush=True,
    )
    for line in _queue_combo_lines(candidates[:will_do]):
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
        t_name = _language_name(session, t_code, lang_name_cache)
        n_name = _language_name(session, n_code, lang_name_cache)
        cefr = feat["cefr"]
        step = feat["step"]
        stem = _pair_stem(feat)
        article_title = feat["title"] or feat["name"]
        labeled_body, chapter_count = _format_chapters_for_prompt(
            feat["text"],
            article_title=article_title,
        )

        catalog = session.get(GrammarCatalog, feat["id"])
        if catalog is None:
            total_failed += 1
            print(
                f"ERROR {stem} {cefr} step={step} {feat['name']} catalog row missing",
                flush=True,
            )
            continue

        if not catalog_has_article(catalog):
            continue
        if catalog.quiz_weight is not None and not overwrite:
            continue

        generation_model = _generation_model(catalog.model or feat.get("model"))

        prompt = _build_prompt(
            t_name=t_name,
            n_name=n_name,
            feature_name=feat["name"],
            feature_description=feat["description"],
            cefr=cefr,
            article_title=article_title,
            labeled_body=labeled_body,
            chapter_count=chapter_count,
        )

        try:
            llm_data, usage = call_gemini_api(
                prompt=prompt,
                system_instruction=None,
                model_name=generation_model,
                temperature=get_gemini_grammar_article_temperature(),
                max_output_tokens=_MAX_OUTPUT_TOKENS,
                response_mime_type_json=True,
            )
        except Exception as exc:
            total_failed += 1
            print(
                f"ERROR {stem} {cefr} step={step} {feat['name']} Gemini failed: {exc}",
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
            replace_quiz_for_catalog(session, catalog, quiz)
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
            f"OK [{generated_in_run}/{will_do}] {stem} {cefr} step={step} {feat['name']} "
            f"weight={quiz.get('weight')} questions={n_questions} "
            f"tokens={usage.get('total_tokens', 0)} cost=${usage.get('cost_usd', 0):.6f}",
            flush=True,
        )

    print(f"Done. generated={total_generated}, failed={total_failed}", flush=True)
    set_run_summary(
        *_queue_combo_lines(did or candidates[:will_do]),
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
            max_pairs=normalize_max_per_run(max_pairs, default=_DEFAULT_MAX_PER_RUN),
        )
    return 0


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    parser = argparse.ArgumentParser(
        description="Generate grammar article quizzes via Gemini Pro",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Replace questions on each generated catalog row.",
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
        help="Stop after considering N missing-quiz candidates. Default: all.",
    )
    parser.add_argument(
        "--max",
        "--max-pairs",
        dest="max_pairs",
        type=int,
        default=_DEFAULT_MAX_PER_RUN,
        metavar="N",
        help="Max quizzes to write this run (default 20; 0 = unlimited).",
    )
    args = parser.parse_args()

    if args.pairs is not None and len(args.pairs) == 0:
        print(
            "ERROR: --pairs requires at least one stem (e.g. --pairs en-it)",
            file=sys.stderr,
        )
        return 1

    return run_quiz_job(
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
