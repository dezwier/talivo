"""
Tag lemmas with grammar catalog features using Gemini (app-default Flash model).

For each lemma (phrase) in a language that has grammar_catalog rows, calls the model
to list all clearly relevant catalog features with confidence scores, designate one
primary (most canonical / best teaching anchor), and writes grammar_tag.

Run from the api/ directory:
  python -m app.crons.jobs.grammar_tag_lemmas
  python -m app.crons.runner --job grammar_tag_lemmas

For Railway data, point DATABASE_URL at your Railway Postgres URL (e.g. in api/.env).
The script prints which DB host/database it is using on startup.

Options:
  --overwrite   If set, delete existing grammar_tag rows for each lemma before tagging.
                Default: only lemmas with no grammar_tag rows (already-tagged lemmas are skipped).
  --languages   Only these ISO-like codes (e.g. en it). Default: all languages that have catalog rows.

Model: platform config ArticleTag model; empty inherits Lemma model.

Progress: section headers and each successful match go to stdout (phrase, language, feature names,
confidence, token/cost, and API-reported cache-read tokens for implicit context caching). Warnings
and errors use logging.

On normal exit, KeyboardInterrupt, or an uncaught exception, a summary report is printed (tags
committed, error counts, aggregated tokens, cache-read totals, and cost).
"""
from __future__ import annotations

import argparse
import logging
import sys
from collections import defaultdict
from dataclasses import dataclass
from typing import Any
from urllib.parse import urlparse

from sqlalchemy import delete, exists, func, or_, select
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.language import Language
from app.models.lemma import Lemma
from app.models.concept import Concept
from app.models.user_lemma_script import UserLemmaScript
from app.services.llm_service import call_gemini_api
from app.services.lemma_script_service import get_default_script_texts_for_lemmas

logger = logging.getLogger(__name__)


@dataclass
class GrammarTagRunStats:
    """Aggregates for end-of-run report (including after KeyboardInterrupt)."""

    lemmas_tagged: int = 0
    errors_gemini: int = 0
    errors_no_valid_tags: int = 0
    skipped_empty_phrase: int = 0
    total_prompt_tokens: int = 0
    total_output_tokens: int = 0
    total_tokens: int = 0
    total_cached_content_tokens: int = 0
    total_thoughts_tokens: int = 0
    gemini_api_successes: int = 0
    total_cost_usd: float = 0.0
    total_cost_input_fresh_usd: float = 0.0
    total_cost_cache_read_usd: float = 0.0
    total_cost_output_visible_usd: float = 0.0
    total_cost_thoughts_usd: float = 0.0
    interrupted: bool = False
    other_exception: str | None = None

    def add_usage(self, usage: dict[str, Any]) -> None:
        self.total_prompt_tokens += int(usage.get("prompt_tokens", 0) or 0)
        self.total_output_tokens += int(usage.get("output_tokens", 0) or 0)
        self.total_tokens += int(usage.get("total_tokens", 0) or 0)
        self.total_cached_content_tokens += int(usage.get("cached_content_token_count", 0) or 0)
        self.total_thoughts_tokens += int(usage.get("thoughts_token_count", 0) or 0)
        self.gemini_api_successes += 1
        self.total_cost_usd += float(usage.get("cost_usd", 0) or 0.0)
        bd = usage.get("cost_breakdown_usd")
        if isinstance(bd, dict):
            self.total_cost_input_fresh_usd += float(bd.get("input_fresh_usd", 0) or 0)
            self.total_cost_cache_read_usd += float(bd.get("cache_read_usd", 0) or 0)
            self.total_cost_output_visible_usd += float(bd.get("output_visible_usd", 0) or 0)
            self.total_cost_thoughts_usd += float(bd.get("thoughts_usd", 0) or 0)


def _print_run_report(stats: GrammarTagRunStats) -> None:
    err_total = stats.errors_gemini + stats.errors_no_valid_tags
    if stats.interrupted:
        status = "interrupted (KeyboardInterrupt)"
    elif stats.other_exception:
        status = f"ended with exception: {stats.other_exception}"
    else:
        status = "complete"
    lines = [
        "",
        "========== grammar_tag_lemmas report ==========",
        f"Status: {status}",
        f"Lemmas tagged (committed): {stats.lemmas_tagged}",
        f"Errors — Gemini API failures: {stats.errors_gemini}",
        f"Errors — no valid tags after API response: {stats.errors_no_valid_tags}",
        f"Errors — total: {err_total}",
        f"Skipped — empty phrase: {stats.skipped_empty_phrase}",
        f"Tokens — prompt (non-cached): {stats.total_prompt_tokens:,}  "
        f"output: {stats.total_output_tokens:,}  thoughts: {stats.total_thoughts_tokens:,}  "
        f"total (API): {stats.total_tokens:,}",
        (
            f"Implicit cache — prompt tokens read from cache (API): "
            f"{stats.total_cached_content_tokens:,}"
            + (
                f"  (avg {stats.total_cached_content_tokens / stats.gemini_api_successes:,.1f} / Gemini call)"
                if stats.gemini_api_successes
                else ""
            )
        ),
        f"Total cost (USD, estimated from published rates): ${stats.total_cost_usd:.6f}",
        "Cost breakdown (USD) — input (non-cached): "
        f"${stats.total_cost_input_fresh_usd:.6f}  cache read: ${stats.total_cost_cache_read_usd:.6f}  "
        f"output (visible): ${stats.total_cost_output_visible_usd:.6f}  "
        f"thoughts (billed as output): ${stats.total_cost_thoughts_usd:.6f}",
        "Pricing reference: https://ai.google.dev/gemini-api/docs/pricing (Standard paid, text)",
        "===============================================",
        "",
    ]
    print("\n".join(lines), flush=True)


# Default: platform config ArticleTag model; empty inherits Lemma model.
# Other Google AI model ids you may set via env include:
#   gemini-2.5-flash
#   gemini-2.5-flash-lite
#   gemini-2.5-pro
#   gemini-3-flash-preview
# (See pricing notes in app.services.llm_service.)

# Base output budget; call_gemini_api doubles this on each JSON-parse retry (up to API cap).
_GRAMMAR_TAG_MAX_OUTPUT_TOKENS = 8192
_GRAMMAR_TAG_REQUEST_TIMEOUT = 120
# Fixed suffix so the lemma is the only varying tail (helps Gemini implicit prefix caching).
_GRAMMAR_TAG_PHRASE_DELIM = "\n\nPhrase to tag:\n"

_TAGGER_INSTRUCTION = """You are a language tagger. The phrase to tag appears after the line "Phrase to tag:" at the end of this message. For that phrase, output a single JSON object with exactly two top-level keys (in this order):

1) "primary": a string equal to exactly one key you will also list under "features". Put this key first in the JSON so it is never cut off.
2) "features": an object whose keys are feature names from the list below and whose values are confidence scores (numbers from 0 to 1). Use one decimal place at most (e.g. 0.9).

Rules:
- Include every feature for which the phrase is a clear, illustrative example of that grammar point. Omit features that are only weakly or tangentially related. There is no maximum number of features.
- Pick exactly one "primary": it must still be fully canonical for the phrase—the best single teaching anchor among the features you listed. Do not choose a weaker fit just to manipulate counts.
- When more than one feature is an equally strong canonical primary, prefer the one with the lower "existing_tagged_lemmas" count in the list below (spread example phrases across the catalog). If still tied, prefer the one with the higher curriculum step (higher step = more advanced / specific in the list).
- Use only keys from the feature list. Keys must match exactly (including dots).
- Output only valid JSON: no markdown fences, no comments, no text before or after the object. Keep the JSON compact (minimal spaces).

Example shape:
{"primary":"syntax.example","features":{"syntax.example":0.85,"morphology.other":0.72}}"""


def _resolve_tagging_model_name(explicit: str | None) -> str:
    if explicit is not None and str(explicit).strip():
        return str(explicit).strip()
    from app.services.platform_config import get_gemini_grammar_tag_model

    return get_gemini_grammar_tag_model()


def _grammar_tag_temperature() -> float:
    from app.services.platform_config import get_gemini_grammar_tag_temperature

    return get_gemini_grammar_tag_temperature()


def _first_cell(row: Any) -> str | None:
    if row is None:
        return None
    try:
        val = row[0]
    except (TypeError, IndexError, KeyError):
        val = row
    if val is None:
        return None
    s = str(val).strip().lower()
    return s or None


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
    rows = session.exec(stmt).all()
    out: set[str] = set()
    for r in rows:
        code = _first_cell(r)
        if code:
            out.add(code)
    return sorted(out)


def _tagged_lemma_counts_by_catalog_id(session: Session, language_code: str) -> dict[int, int]:
    """How many lemmas (in this learning language) already have a grammar_tag link per catalog feature."""
    lc = (language_code or "").strip().lower()
    if not lc:
        return {}
    stmt = (
        select(
            GrammarCatalogLemma.grammar_catalog_id,
            func.count(GrammarCatalogLemma.lemma_id),
        )
        .join(Lemma, Lemma.id == GrammarCatalogLemma.lemma_id)
        .where(Lemma.language_code == lc)
        .group_by(GrammarCatalogLemma.grammar_catalog_id)
    )
    out: dict[int, int] = {}
    for row in session.exec(stmt).all():
        cid = row[0]
        if cid is None:
            continue
        out[int(cid)] = int(row[1] or 0)
    return out


def _load_catalog_maps(
    session: Session, language_code: str
) -> tuple[dict[str, int], list[str], dict[int, int], dict[int, int]]:
    stmt = select(GrammarCatalog).where(GrammarCatalog.language_code == language_code)
    rows = list(session.scalars(stmt))
    name_to_id: dict[str, int] = {}
    id_to_step: dict[int, int] = {}
    for row in rows:
        if row.id is None:
            continue
        name_to_id[row.name] = row.id
        id_to_step[row.id] = int(row.step) if row.step is not None else -1
    id_to_tagged = _tagged_lemma_counts_by_catalog_id(session, language_code)
    # Stable order: curriculum step ascending, then name (aligns prompt with "higher step = more advanced").
    names_sorted = sorted(
        name_to_id.keys(),
        key=lambda n: (id_to_step.get(name_to_id[n], -1), n),
    )
    feature_lines = [
        f"{n} (step={id_to_step.get(name_to_id[n], -1)}, "
        f"existing_tagged_lemmas={id_to_tagged.get(name_to_id[n], 0)})"
        for n in names_sorted
    ]
    return name_to_id, feature_lines, id_to_step, id_to_tagged


def _build_static_tagging_prefix(language_name: str, feature_lines: list[str]) -> str:
    """Shared prompt prefix for all lemmas in this language (identical bytes for implicit caching)."""
    lines = "\n".join(feature_lines)
    return (
        f"{_TAGGER_INSTRUCTION}\n\n"
        f"Language (full name): {language_name}\n\n"
        "Complete feature list: each line is `FEATURE_KEY (step=…, existing_tagged_lemmas=…)`. "
        "Use only FEATURE_KEY (the exact text before the first ' (') as JSON keys.\n"
        f"{lines}"
    )


def _build_grammar_tag_user_prompt(static_prefix: str, phrase: str) -> str:
    return f"{static_prefix}{_GRAMMAR_TAG_PHRASE_DELIM}{phrase}"


def _parse_tag_response(
    raw: object,
    name_to_id: dict[str, int],
    id_to_step: dict[int, int],
    id_to_tagged: dict[int, int],
    language_code: str,
) -> tuple[list[tuple[int, float]], int, bool]:
    """
    Returns (scored_pairs_sorted_by_conf_desc, primary_catalog_id, primary_was_fallback).
    scored_pairs may be empty.
    """
    if not isinstance(raw, dict):
        logger.warning("language %s: expected JSON object, got %s", language_code, type(raw).__name__)
        return [], 0, True

    primary_name: str | None = None
    feat_obj: dict[Any, Any] | None = None
    features_val = raw.get("features")
    if isinstance(features_val, dict):
        feat_obj = features_val
        p = raw.get("primary")
        if isinstance(p, str) and p.strip():
            primary_name = p.strip()
    else:
        feat_obj = {}
        for key, val in raw.items():
            if key == "primary":
                if isinstance(val, str) and val.strip():
                    primary_name = val.strip()
                continue
            if isinstance(key, str):
                feat_obj[key] = val

    pairs: list[tuple[str, float]] = []
    for key, val in feat_obj.items():
        if not isinstance(key, str):
            continue
        try:
            conf = float(val)
        except (TypeError, ValueError):
            logger.warning("lemma: skip key %r (not a float confidence)", key)
            continue
        conf = max(0.0, min(1.0, conf))
        pairs.append((key, conf))

    pairs.sort(key=lambda x: -x[1])
    scored: list[tuple[int, float]] = []
    seen_ids: set[int] = set()
    for name, conf in pairs:
        gid = name_to_id.get(name)
        if gid is None:
            logger.warning("unknown catalog name for %s: %r", language_code, name)
            continue
        if gid in seen_ids:
            continue
        seen_ids.add(gid)
        scored.append((gid, conf))

    if not scored:
        return [], 0, True

    accepted = {gid for gid, _ in scored}
    candidate_primary = name_to_id.get(primary_name) if primary_name else None
    used_fallback = candidate_primary is None or candidate_primary not in accepted

    if used_fallback:
        conf_by_id = dict(scored)
        # Align with prompt: highest step, then fewest existing tags, then highest confidence.
        primary_id = max(
            accepted,
            key=lambda g: (
                id_to_step.get(g, -1),
                -id_to_tagged.get(g, 0),
                conf_by_id.get(g, 0.0),
            ),
        )
    else:
        assert candidate_primary is not None
        primary_id = candidate_primary

    return scored, primary_id, used_fallback


def _fetch_lemmas(
    session: Session,
    language_codes: list[str],
    *,
    overwrite: bool,
) -> list[Lemma]:
    if not language_codes:
        return []
    sentence_concept = or_(Concept.word_type.is_(None), func.trim(Concept.word_type) == "")
    if overwrite:
        stmt = (
            select(Lemma)
            .join(Concept, Concept.id == Lemma.concept_id)
            .where(Lemma.language_code.in_(language_codes), sentence_concept)
        )
    else:
        has_link = exists(select(1).where(GrammarCatalogLemma.lemma_id == Lemma.id))
        stmt = (
            select(Lemma)
            .join(Concept, Concept.id == Lemma.concept_id)
            .where(Lemma.language_code.in_(language_codes), sentence_concept, ~has_link)
        )
    return list(session.scalars(stmt))


def _count_lemmas_in_languages(session: Session, language_codes: list[str]) -> int:
    if not language_codes:
        return 0
    sentence_concept = or_(Concept.word_type.is_(None), func.trim(Concept.word_type) == "")
    stmt = (
        select(func.count())
        .select_from(Lemma)
        .join(Concept, Concept.id == Lemma.concept_id)
        .where(Lemma.language_code.in_(language_codes), sentence_concept)
    )
    row = session.exec(stmt).one()
    return int(row[0])


def _count_lemmas_without_catalog_links(session: Session, language_codes: list[str]) -> int:
    if not language_codes:
        return 0
    sentence_concept = or_(Concept.word_type.is_(None), func.trim(Concept.word_type) == "")
    has_link = exists(select(1).where(GrammarCatalogLemma.lemma_id == Lemma.id))
    stmt = (
        select(func.count())
        .select_from(Lemma)
        .join(Concept, Concept.id == Lemma.concept_id)
        .where(Lemma.language_code.in_(language_codes), sentence_concept, ~has_link)
    )
    row = session.exec(stmt).one()
    return int(row[0])


def _delete_word_concept_tags(session: Session, language_codes: list[str]) -> int:
    """Delete grammar tags for lemmas whose concept has a non-empty word_type."""
    if not language_codes:
        return 0
    lemma_ids_stmt = (
        select(Lemma.id)
        .join(Concept, Concept.id == Lemma.concept_id)
        .where(
            Lemma.language_code.in_(language_codes),
            Concept.word_type.isnot(None),
            func.trim(Concept.word_type) != "",
        )
    )
    lemma_ids: list[int] = []
    for row in session.exec(lemma_ids_stmt).all():
        val = _first_cell(row)
        if val is None:
            continue
        try:
            lemma_ids.append(int(val))
        except (TypeError, ValueError):
            continue
    if not lemma_ids:
        return 0
    delete_stmt = delete(GrammarCatalogLemma).where(GrammarCatalogLemma.lemma_id.in_(lemma_ids))
    res = session.exec(delete_stmt)
    session.commit()
    return int(res.rowcount or 0)


def _lemma_priority_by_id(session: Session, lemma_ids: list[int]) -> dict[int, tuple[int, int]]:
    if not lemma_ids:
        return {}
    stmt = (
        select(
            UserLemmaScript.lemma_id,
            func.max(UserLemmaScript.leitner_bin),
            func.count(func.distinct(UserLemmaScript.user_id)),
        )
        .where(UserLemmaScript.lemma_id.in_(lemma_ids))
        .group_by(UserLemmaScript.lemma_id)
    )
    out: dict[int, tuple[int, int]] = {}
    for row in session.exec(stmt).all():
        lemma_id = int(row[0])
        max_bin = int(row[1] or 0)
        usage_count = int(row[2] or 0)
        out[lemma_id] = (max_bin, usage_count)
    return out


def run(
    session: Session,
    *,
    overwrite: bool,
    one_off: bool,
    language_filter: set[str] | None,
    model_name: str,
    stats: GrammarTagRunStats,
) -> None:
    with_catalog = _language_codes_with_catalog(session)
    if language_filter is not None:
        catalog_set = set(with_catalog)
        codes = sorted(catalog_set & language_filter)
        missing = language_filter - catalog_set
        for c in sorted(missing):
            logger.warning("language %r has no grammar_catalog rows; skipping", c)
    else:
        codes = with_catalog

    if not codes:
        logger.info("No languages with grammar_catalog rows (after filter). Nothing to do.")
        return

    if one_off:
        removed_word_tags = _delete_word_concept_tags(session, codes)
        if removed_word_tags:
            print(
                f"One-off cleanup: removed {removed_word_tags} grammar_tag row(s) from word concepts.",
                flush=True,
            )

    total_tagged = 0
    total_lemmas = _count_lemmas_in_languages(session, codes)
    untagged = _count_lemmas_without_catalog_links(session, codes)
    print(f"Using model: {model_name}", flush=True)
    print(_db_target_line(settings.database_url), flush=True)
    print(
        f"Languages with grammar_catalog: {', '.join(codes)} "
        f"({len(codes)} code(s))",
        flush=True,
    )
    print(
        f"Sentence lemmas (concept.word_type missing) in those languages: {total_lemmas} total; "
        f"with no grammar_tag row yet: {untagged}",
        flush=True,
    )
    if not overwrite and untagged == 0 and total_lemmas > 0:
        print(
            "Default mode only tags lemmas that have no links yet. "
            "All matching lemmas already have tags. "
            "Re-run with --overwrite to replace them (deletes old links per lemma first).",
            flush=True,
        )
    elif total_lemmas == 0:
        print(
            "No lemmas use these language codes (check language_code on lemma rows vs catalog).",
            flush=True,
        )
    print("", flush=True)

    lemmas = _fetch_lemmas(session, codes, overwrite=overwrite)
    by_lang: dict[str, list[Lemma]] = defaultdict(list)
    for lem in lemmas:
        by_lang[lem.language_code].append(lem)

    for lang_code in sorted(by_lang.keys()):
        lang_rows = by_lang[lang_code]
        default_text_by_lemma_id = get_default_script_texts_for_lemmas(
            session,
            [lem.id for lem in lang_rows if lem.id is not None],
        )
        priority_map = _lemma_priority_by_id(
            session,
            [lem.id for lem in lang_rows if lem.id is not None],
        )
        lang_rows.sort(
            key=lambda lem: (
                -priority_map.get(lem.id, (0, 0))[0],
                -priority_map.get(lem.id, (0, 0))[1],
                default_text_by_lemma_id.get(int(lem.id or 0), "").lower(),
            )
        )
        lang = session.get(Language, lang_code)
        language_name = lang.name if lang else lang_code
        name_to_id, feature_lines, id_to_step, id_to_tagged = _load_catalog_maps(session, lang_code)
        if not name_to_id:
            logger.warning("no grammar_catalog rows for %s", lang_code)
            continue
        id_to_name = {i: n for n, i in name_to_id.items()}
        static_prefix = _build_static_tagging_prefix(language_name, feature_lines)
        print(f"\n── {lang_code} ({language_name}) — {len(lang_rows)} lemma(s) ──\n", flush=True)

        for lem in lang_rows:
            phrase = default_text_by_lemma_id.get(int(lem.id or 0), "").strip()
            if not phrase:
                logger.warning("skip lemma id=%s: empty term", lem.id)
                stats.skipped_empty_phrase += 1
                continue
            user_prompt = _build_grammar_tag_user_prompt(static_prefix, phrase)
            try:
                llm_data, usage = call_gemini_api(
                    user_prompt,
                    system_instruction=None,
                    model_name=model_name,
                    max_output_tokens=_GRAMMAR_TAG_MAX_OUTPUT_TOKENS,
                    response_mime_type_json=True,
                    temperature=_grammar_tag_temperature(),
                    timeout_seconds=_GRAMMAR_TAG_REQUEST_TIMEOUT,
                )
            except Exception as e:
                logger.error("lemma id=%s phrase=%r: Gemini failed: %s", lem.id, phrase, e)
                stats.errors_gemini += 1
                continue

            stats.add_usage(usage)

            scored, primary_id, primary_fallback = _parse_tag_response(
                llm_data, name_to_id, id_to_step, id_to_tagged, lang_code
            )
            if not scored:
                logger.warning("lemma id=%s: no valid scores from model", lem.id)
                stats.errors_no_valid_tags += 1
                continue

            if overwrite:
                session.exec(delete(GrammarCatalogLemma).where(GrammarCatalogLemma.lemma_id == lem.id))

            for gid, conf in scored:
                session.add(
                    GrammarCatalogLemma(
                        grammar_catalog_id=gid,
                        lemma_id=lem.id,
                        confidence_score=conf,
                        is_primary=(gid == primary_id),
                    )
                )
            session.commit()
            total_tagged += 1
            stats.lemmas_tagged += 1
            print(f"  phrase: {phrase!r}", flush=True)
            print(f"  language: {lang_code} ({language_name})  |  lemma_id={lem.id}", flush=True)
            primary_label = id_to_name.get(primary_id, f"<id {primary_id}>")
            fb = " (fallback: step, then fewest tagged lemmas, then confidence)" if primary_fallback else ""
            print(f"  primary: {primary_label}{fb}", flush=True)
            print("  tags:", flush=True)
            for gid, conf in scored:
                feat = id_to_name.get(gid, f"<id {gid}>")
                star = " *" if gid == primary_id else ""
                print(f"    • {feat}  →  confidence {conf:.2f}{star}", flush=True)
            cache_n = int(usage.get("cached_content_token_count", 0) or 0)
            in_tok = int(usage.get("prompt_tokens", 0) or 0)
            out_tok = int(usage.get("output_tokens", 0) or 0)
            think_tok = int(usage.get("thoughts_token_count", 0) or 0)
            tot_tok = int(usage.get("total_tokens", 0) or 0)
            accounted = in_tok + cache_n + out_tok + think_tok
            think_seg = f" + thoughts {think_tok}" if think_tok else ""
            delta = tot_tok - accounted
            mismatch = f", Δ {delta} not itemized" if tot_tok and delta != 0 else ""
            bd = usage.get("cost_breakdown_usd")
            bd_line = ""
            if isinstance(bd, dict):
                bd_line = (
                    f" | cost (est): input ${float(bd.get('input_fresh_usd', 0) or 0):.6f}, "
                    f"cache ${float(bd.get('cache_read_usd', 0) or 0):.6f}, "
                    f"output ${float(bd.get('output_visible_usd', 0) or 0):.6f}, "
                    f"thoughts ${float(bd.get('thoughts_usd', 0) or 0):.6f}"
                )
            print(
                f"  usage: prompt {in_tok} (non-cached) + implicit cache {cache_n}"
                f" + output {out_tok}{think_seg} = {accounted} accounted, "
                f"total {tot_tok} (API){mismatch}, "
                f"${float(usage.get('cost_usd', 0) or 0):.6f}{bd_line}",
                flush=True,
            )
            print("", flush=True)

    print(f"Done. Lemmas tagged this run: {total_tagged}", flush=True)


def run_tag_job(
    *,
    overwrite: bool = False,
    one_off: bool = False,
    languages: list[str] | None = None,
    model_name: str | None = None,
) -> int:
    if languages is not None and len(languages) == 0:
        print("ERROR: languages list must be non-empty when provided", file=sys.stderr)
        return 1
    filter_set = None
    if languages is not None:
        filter_set = {c.lower() for c in languages}
    m = _resolve_tagging_model_name(model_name)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    stats = GrammarTagRunStats()
    exit_code = 0
    try:
        with Session(engine) as session:
            run(
                session,
                overwrite=overwrite,
                one_off=one_off,
                language_filter=filter_set,
                model_name=m,
                stats=stats,
            )
    except KeyboardInterrupt:
        stats.interrupted = True
        logger.warning("Interrupted by user (KeyboardInterrupt)")
        exit_code = 130
    except Exception as e:
        stats.other_exception = f"{type(e).__name__}: {e}"
        logger.exception("grammar_tag_lemmas job failed")
        exit_code = 1
    finally:
        _print_run_report(stats)
    return exit_code


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Tag lemmas with grammar_catalog features via Gemini",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Delete existing grammar_tag rows for each lemma before tagging",
    )
    parser.add_argument(
        "--languages",
        nargs="*",
        default=None,
        metavar="CODE",
        help="Only these language codes (default: all languages that have catalog rows)",
    )
    args = parser.parse_args()
    if args.languages is not None and len(args.languages) == 0:
        print("ERROR: --languages requires at least one code (e.g. --languages it en)", file=sys.stderr)
        return 1

    model_name = _resolve_tagging_model_name(None)
    return run_tag_job(
        overwrite=args.overwrite,
        one_off=True,
        languages=args.languages,
        model_name=model_name,
    )


if __name__ == "__main__":
    raise SystemExit(main())
