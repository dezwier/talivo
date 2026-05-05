"""
Backfill `grammar_breakdown` for every (lemma, native) pair that is still missing a cache row,
for each (learning language, native) combo that at least one qualifying user has (learning ≠ native).
Candidates are **lemmas the user can see in the dictionary**: same visibility rules as
``apply_user_id_filter`` (own concepts, subscribed public topics, editable/shared topics)—**not**
``user_lemma_script`` rows (those are created when a lesson is completed / exercises run).

Counts are **aggregated across all users** with that (learning, native) pair (e.g. `nl -> lt` sums
every nl‑learner with native lt), not a single account.

Lesson-based priority still uses exercises tied to `user_lemma_script` (practice volume); lemmas never
practiced get zero lesson weight but remain eligible if dictionary-visible.

A `grammar_breakdown` row counts as cached only if it passes the same JSON validation as
`GET /grammar-breakdown/.../exists` (invalid or corrupt rows are treated as missing and will be
regenerated).

Uses the same `get_or_create_breakdown` path as the API (no daily quota). Prioritizes by:
1) lesson sessions that included the lemma for users in that (learning, native) cohort (desc)
2) number of users with that learning–native pair (desc)

Run from the api/ directory:
  python -m app.crons.jobs.grammar_breakdown_prefill
  python -m app.crons.runner --job grammar_breakdown_prefill

Options (CLI):
  --max-items N   Stop after N successful generations (default 100)
  --languages     Only lemma/target language codes (e.g. nl fr)
  --dry-run       Print ordered work list without calling Gemini
"""

from __future__ import annotations

import argparse
import logging
import sys
from collections import Counter
from typing import Any
from urllib.parse import urlparse

from sqlalchemy import exists, false, func, or_, select, true, tuple_
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.exercise import Exercise
from app.models.grammar_breakdown import GrammarBreakdown
from app.models.language import Language
from app.models.lemma import Lemma
from app.models.lesson import Lesson
from app.models.topic import Topic
from app.models.user import User
from app.models.user_lemma_script import UserLemmaScript
from app.models.enums import TopicVisibility
from app.services.filter_service import concept_dictionary_visible_for_user
from app.services.grammar_breakdown_service import (
    get_or_create_breakdown,
    lemma_entry_kind_str,
    stored_breakdown_explanation_is_valid,
)
from app.services.lemma_script_service import get_default_script_text_for_lemma
from app.services.prompt_service import LANGUAGE_CODE_TO_NAME

logger = logging.getLogger(__name__)


def _combo_counts(
    rows: list[tuple[int, str, str, int, int]],
) -> Counter[tuple[str, str]]:
    """Count lemmas per (target_lang, native_lang) pair."""
    c: Counter[tuple[str, str]] = Counter()
    for r in rows:
        c[(r[1], r[2])] += 1
    return c


def _print_combo_breakdown(
    title: str,
    ctr: Counter[tuple[str, str]],
    *,
    log_key: str,
) -> None:
    if not ctr:
        print(f"{title} (none)", flush=True)
        logger.info("grammar_breakdown_prefill %s: empty", log_key)
        return
    print(title, flush=True)
    ordered = sorted(ctr.items(), key=lambda x: (-x[1], x[0][0], x[0][1]))
    payload: dict[str, int] = {}
    for (target, native), n in ordered:
        key = f"{target}->{native}"
        payload[key] = n
        print(f"  {target} -> {native}: {n}", flush=True)
    logger.info("grammar_breakdown_prefill %s: %s", log_key, payload)


def _queue_combo_counts(
    rows: list[tuple[int, str, str, int, int, int]],
) -> Counter[tuple[str, str]]:
    """Count queued candidate rows per (target_lang, explain_lang)."""
    c: Counter[tuple[str, str]] = Counter()
    for _lemma_id, target, explain, _lc, _uc, _source in rows:
        c[(target, explain)] += 1
    return c


def _print_source_mix(rows: list[tuple[int, str, str, int, int, int]]) -> None:
    direct = 0
    public = 0
    for _lemma_id, _target, _explain, _lc, _uc, source in rows:
        if source == 0:
            direct += 1
        else:
            public += 1
    print(
        f"Queue source mix: direct dictionary-visible={direct} | public enrichment={public}",
        flush=True,
    )


def _phrase_for_log(session: Session, lemma_id: int, *, max_len: int = 200) -> str:
    raw = get_default_script_text_for_lemma(session, lemma_id)
    p = (raw or "").strip() or "(no surface text)"
    if len(p) > max_len:
        return p[: max_len - 1] + "…"
    return p


def _db_target_line(database_url: str) -> str:
    if not database_url.strip():
        return "DATABASE_URL is empty — set it (e.g. in api/.env)."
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


def _pair_user_counts(session: Session) -> dict[tuple[str, str], int]:
    """
    Distinct users per (lang_learning, lang_native) with at least one dictionary-visible lemma in the
    learning language (same rules as dictionary filter); learning != native.
    """
    stmt = (
        select(
            func.lower(User.lang_learning),
            func.lower(User.lang_native),
            func.count(func.distinct(User.id)),
        )
        .select_from(User)
        .join(Lemma, func.lower(User.lang_learning) == func.lower(Lemma.language_code))
        .join(Concept, Lemma.concept_id == Concept.id)
        .where(concept_dictionary_visible_for_user(User.id))
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.lower(User.lang_learning) != func.lower(User.lang_native))
        .group_by(func.lower(User.lang_learning), func.lower(User.lang_native))
    )
    out: dict[tuple[str, str], int] = {}
    for row in session.exec(stmt).all():
        t, n, c = row[0], row[1], row[2]
        if not t or not n:
            continue
        out[(str(t).strip().lower(), str(n).strip().lower())] = int(c or 0)
    return out


def _public_pair_user_counts(session: Session) -> dict[tuple[str, str], int]:
    """
    Distinct users per (target, explain) pair for public-deck enrichment.
    Only learning -> native is allowed (same orientation as direct dictionary candidates).
    """
    learning = func.lower(func.trim(User.lang_learning))
    native = func.lower(func.trim(User.lang_native))

    stmt = (
        select(
            learning.label("target"),
            native.label("explain"),
            func.count(func.distinct(User.id)),
        )
        .select_from(User)
        .where(User.lang_learning.isnot(None))
        .where(func.trim(User.lang_learning) != "")
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(learning != native)
        .group_by(learning, native)
    )

    out: dict[tuple[str, str], int] = {}
    for target_raw, explain_raw, cnt in session.exec(stmt).all():
        target = str(target_raw or "").strip().lower()
        explain = str(explain_raw or "").strip().lower()
        if not target or not explain or target == explain:
            continue
        out[(target, explain)] = int(cnt or 0)
    return out


def _lesson_counts_by_lemma_native(session: Session) -> dict[tuple[int, str], int]:
    """Lesson counts from exercises (user_lemma_script); used as priority weight only."""
    stmt = (
        select(
            Lemma.id,
            func.lower(User.lang_native),
            func.count(func.distinct(Lesson.id)),
        )
        .select_from(Lesson)
        .join(User, Lesson.user_id == User.id)
        .join(Exercise, Exercise.lesson_id == Lesson.id)
        .join(UserLemmaScript, Exercise.user_lemma_script_id == UserLemmaScript.id)
        .join(Lemma, UserLemmaScript.lemma_id == Lemma.id)
        .where(func.lower(User.lang_learning) == func.lower(Lemma.language_code))
        .where(func.lower(Lesson.learning_language) == func.lower(Lemma.language_code))
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.lower(User.lang_learning) != func.lower(User.lang_native))
        .group_by(Lemma.id, func.lower(User.lang_native))
    )
    out: dict[tuple[int, str], int] = {}
    for lemma_id, native_l, cnt in session.exec(stmt).all():
        if lemma_id is None:
            continue
        nk = str(native_l or "").strip().lower()
        if not nk:
            continue
        out[(int(lemma_id), nk)] = int(cnt or 0)
    return out


def _native_language_supported(session: Session, native_code: str) -> bool:
    n = native_code.strip().lower()
    stmt = select(Language.code).where(func.lower(Language.code) == n).limit(1)
    return session.exec(stmt).first() is not None


def _invalid_breakdown_pairs_accessible(
    session: Session,
    *,
    pair_user_counts: dict[tuple[str, str], int],
    language_filter: set[str] | None,
) -> set[tuple[int, str]]:
    """
    (lemma_id, native_lower) where a grammar_breakdown row exists for the user's native language but the
    stored payload is not valid per get_existing_breakdown, and the lemma is dictionary-visible to that user.
    """
    eligible_pairs = set(pair_user_counts.keys())
    if not eligible_pairs:
        return set()

    targets: set[str] = {t for t, _ in eligible_pairs}
    if language_filter is not None:
        targets &= language_filter
    targets = {t for t in targets if t in LANGUAGE_CODE_TO_NAME}
    if not targets:
        return set()

    stmt = (
        select(
            GrammarBreakdown,
            Lemma.language_code,
            Lemma.entry_kind,
            func.lower(func.trim(User.lang_native)),
        )
        .select_from(GrammarBreakdown)
        .join(Lemma, GrammarBreakdown.lemma_id == Lemma.id)
        .join(Concept, Lemma.concept_id == Concept.id)
        .join(User, func.lower(User.lang_learning) == func.lower(Lemma.language_code))
        .where(concept_dictionary_visible_for_user(User.id))
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.lower(User.lang_learning) != func.lower(User.lang_native))
        .where(func.lower(Lemma.language_code).in_(list(targets)))
        .where(func.lower(GrammarBreakdown.explanation_language_code) == func.lower(User.lang_native))
    )

    supported_cache: dict[str, bool] = {}

    def native_ok(code: str) -> bool:
        if code not in supported_cache:
            supported_cache[code] = _native_language_supported(session, code)
        return supported_cache[code]

    seen_gb_ids: set[int] = set()
    invalid: set[tuple[int, str]] = set()

    for row in session.exec(stmt).all():
        gb, lemma_lang_raw, entry_kind_raw, native_raw = row[0], row[1], row[2], row[3]
        if gb.id is not None and gb.id in seen_gb_ids:
            continue
        if gb.id is not None:
            seen_gb_ids.add(gb.id)

        native = str(native_raw or "").strip().lower()
        target = str(lemma_lang_raw or "").strip().lower()
        if not target or not native:
            continue
        if (target, native) not in eligible_pairs:
            continue
        if native == target:
            continue
        if not native_ok(native):
            continue
        if stored_breakdown_explanation_is_valid(
            gb.explanation or "",
            lemma_entry_kind_str(entry_kind_raw),
        ):
            continue
        invalid.add((int(gb.lemma_id), native))

    return invalid


def _row_needs_grammar_breakdown(
    invalid_breakdown_pairs: set[tuple[int, str]],
) -> Any:
    """
    SQL predicate: user–lemma row needs a usable cache — no DB row, or (lemma, native) has an invalid row.
    Aligns with GET /grammar-breakdown/.../exists.
    """
    no_row = ~exists(
        select(1)
        .select_from(GrammarBreakdown)
        .where(
            GrammarBreakdown.lemma_id == Lemma.id,
            func.lower(GrammarBreakdown.explanation_language_code) == func.lower(User.lang_native),
        )
    )
    if not invalid_breakdown_pairs:
        return no_row
    return or_(
        no_row,
        tuple_(Lemma.id, func.lower(func.trim(User.lang_native))).in_(
            list(invalid_breakdown_pairs),
        ),
    )


def _fetch_missing_candidates(
    session: Session,
    *,
    pair_user_counts: dict[tuple[str, str], int],
    language_filter: set[str] | None,
    invalid_breakdown_pairs: set[tuple[int, str]],
) -> list[tuple[int, str, str]]:
    """
    Missing usable grammar_breakdown for dictionary-visible lemmas: user's language pair matches the lemma
    language, target != native, pair is in pair_user_counts, and there is no valid cached breakdown.
    """
    eligible_pairs = set(pair_user_counts.keys())
    if not eligible_pairs:
        return []

    targets: set[str] = {t for t, _ in eligible_pairs}
    if language_filter is not None:
        targets &= language_filter
    targets = {t for t in targets if t in LANGUAGE_CODE_TO_NAME}
    if not targets:
        return []

    needs_breakdown = _row_needs_grammar_breakdown(invalid_breakdown_pairs)

    stmt = (
        select(Lemma.id, Lemma.language_code, func.lower(func.trim(User.lang_native)))
        .select_from(User)
        .join(Lemma, func.lower(User.lang_learning) == func.lower(Lemma.language_code))
        .join(Concept, Lemma.concept_id == Concept.id)
        .where(concept_dictionary_visible_for_user(User.id))
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.lower(User.lang_learning) != func.lower(User.lang_native))
        .where(func.lower(Lemma.language_code).in_(list(targets)))
        .where(needs_breakdown)
        .distinct()
    )

    rows = list(session.exec(stmt).all())
    supported_cache: dict[str, bool] = {}

    def native_ok(code: str) -> bool:
        if code not in supported_cache:
            supported_cache[code] = _native_language_supported(session, code)
        return supported_cache[code]

    out: list[tuple[int, str, str]] = []
    seen: set[tuple[int, str]] = set()

    for lemma_id_raw, lang_code, native_raw in rows:
        if lemma_id_raw is None:
            continue
        lemma_id = int(lemma_id_raw)
        target = str(lang_code or "").strip().lower()
        native = str(native_raw or "").strip().lower()
        if not target or not native:
            continue
        if (target, native) not in eligible_pairs:
            continue
        if native == target:
            continue
        if not native_ok(native):
            continue
        key = (lemma_id, native)
        if key in seen:
            continue
        seen.add(key)
        out.append((lemma_id, target, native))

    return out


def _fetch_public_deck_candidates(
    session: Session,
    *,
    pair_user_counts: dict[tuple[str, str], int],
    language_filter: set[str] | None,
    invalid_breakdown_pairs: set[tuple[int, str]],
) -> list[tuple[int, str, str]]:
    """
    Lowest-priority enrichment source: public-topic lemmas for learning->native only,
    aggregated cohort-wide by pair_user_counts.
    """
    eligible_pairs = set(pair_user_counts.keys())
    if not eligible_pairs:
        return []

    targets: set[str] = {t for t, _ in eligible_pairs}
    if language_filter is not None:
        targets &= language_filter
    targets = {t for t in targets if t in LANGUAGE_CODE_TO_NAME}
    if not targets:
        return []

    learning = func.lower(func.trim(User.lang_learning))
    native = func.lower(func.trim(User.lang_native))

    public_needs_breakdown_learning = or_(
        ~exists(
            select(1)
            .select_from(GrammarBreakdown)
            .where(
                GrammarBreakdown.lemma_id == Lemma.id,
                func.lower(GrammarBreakdown.explanation_language_code) == native,
            )
        ),
        tuple_(Lemma.id, native).in_(list(invalid_breakdown_pairs)) if invalid_breakdown_pairs else false(),
    )
    public_rows = (
        select(
            Lemma.id,
            func.lower(Lemma.language_code),
            native,
        )
        .select_from(Lemma)
        .join(Concept, Lemma.concept_id == Concept.id)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .join(User, true())
        .where(Topic.visibility == TopicVisibility.PUBLIC.value)
        .where(User.lang_learning.isnot(None))
        .where(func.trim(User.lang_learning) != "")
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(learning != native)
        .where(func.lower(Lemma.language_code).in_(list(targets)))
        .where(func.lower(Lemma.language_code) == learning)
        .where(public_needs_breakdown_learning)
        .distinct()
    )

    rows = list(session.exec(public_rows).all())
    supported_cache: dict[str, bool] = {}

    def native_ok(code: str) -> bool:
        if code not in supported_cache:
            supported_cache[code] = _native_language_supported(session, code)
        return supported_cache[code]

    out: list[tuple[int, str, str]] = []
    seen: set[tuple[int, str]] = set()
    for lemma_id_raw, target_raw, explain_raw in rows:
        if lemma_id_raw is None:
            continue
        lemma_id = int(lemma_id_raw)
        target = str(target_raw or "").strip().lower()
        explain = str(explain_raw or "").strip().lower()
        if not target or not explain or target == explain:
            continue
        if (target, explain) not in eligible_pairs:
            continue
        if not native_ok(explain):
            continue
        key = (lemma_id, explain)
        if key in seen:
            continue
        seen.add(key)
        out.append((lemma_id, target, explain))

    return out


def _lemma_and_card_counts_missing_by_combo(
    session: Session,
    *,
    pair_user_counts: dict[tuple[str, str], int],
    language_filter: set[str] | None,
    invalid_breakdown_pairs: set[tuple[int, str]],
) -> tuple[list[tuple[str, str, int, int]], int, int]:
    """
    For each (target, native), count (1) distinct lemmas without usable grammar_breakdown and (2) user–lemma
    pairs (dictionary-visible rows) for those lemmas. Summed cohort-wide. Distinct lemmas vs pairs diverges when
    many users can see the same lemma.
    """
    eligible_pairs = set(pair_user_counts.keys())
    if not eligible_pairs:
        return [], 0, 0

    targets: set[str] = {t for t, _ in eligible_pairs}
    if language_filter is not None:
        targets &= language_filter
    targets = {t for t in targets if t in LANGUAGE_CODE_TO_NAME}
    if not targets:
        return [], 0, 0

    needs_breakdown = _row_needs_grammar_breakdown(invalid_breakdown_pairs)

    stmt = (
        select(
            func.lower(Lemma.language_code),
            func.lower(func.trim(User.lang_native)),
            func.count(func.distinct(Lemma.id)),
            func.count(User.id),
        )
        .select_from(User)
        .join(Lemma, func.lower(User.lang_learning) == func.lower(Lemma.language_code))
        .join(Concept, Lemma.concept_id == Concept.id)
        .where(concept_dictionary_visible_for_user(User.id))
        .where(User.lang_native.isnot(None))
        .where(func.trim(User.lang_native) != "")
        .where(func.lower(User.lang_learning) != func.lower(User.lang_native))
        .where(func.lower(Lemma.language_code).in_(list(targets)))
        .where(needs_breakdown)
        .group_by(func.lower(Lemma.language_code), func.lower(func.trim(User.lang_native)))
    )

    supported_cache: dict[str, bool] = {}

    def native_ok(code: str) -> bool:
        if code not in supported_cache:
            supported_cache[code] = _native_language_supported(session, code)
        return supported_cache[code]

    rows_out: list[tuple[str, str, int, int]] = []
    for raw in session.exec(stmt).all():
        t_raw, n_raw, n_lem, n_cards = raw[0], raw[1], raw[2], raw[3]
        target = str(t_raw or "").strip().lower()
        native = str(n_raw or "").strip().lower()
        if not target or not native:
            continue
        if (target, native) not in eligible_pairs:
            continue
        if native == target:
            continue
        if not native_ok(native):
            continue
        rows_out.append(
            (target, native, int(n_lem or 0), int(n_cards or 0)),
        )

    rows_out.sort(key=lambda r: (-r[3], -r[2], r[0], r[1]))
    tot_lem = sum(r[2] for r in rows_out)
    tot_cards = sum(r[3] for r in rows_out)
    return rows_out, tot_lem, tot_cards


def _print_lemma_vs_card_rows(
    title: str,
    rows: list[tuple[str, str, int, int]],
    *,
    log_key: str,
) -> None:
    if not rows:
        print(f"{title} (none)", flush=True)
        logger.info("grammar_breakdown_prefill %s: empty", log_key)
        return
    print(title, flush=True)
    payload: dict[str, dict[str, int]] = {}
    for target, native, n_lem, n_cards in rows:
        key = f"{target}->{native}"
        payload[key] = {"distinct_lemmas": n_lem, "user_lemma_access_rows": n_cards}
        print(
            f"  {target} -> {native}: {n_lem} lemma(s) to generate  |  {n_cards} user–lemma row(s) "
            f"(dictionary visibility, all users this pair)",
            flush=True,
        )
    logger.info("grammar_breakdown_prefill %s: %s", log_key, payload)


def run(
    session: Session,
    *,
    max_items: int,
    language_filter: set[str] | None,
    dry_run: bool,
) -> dict[str, Any]:
    """Returns summary stats."""
    pair_user_counts = _pair_user_counts(session)
    public_pair_user_counts = _public_pair_user_counts(session)
    lesson_counts = _lesson_counts_by_lemma_native(session)
    invalid_breakdown_pairs = _invalid_breakdown_pairs_accessible(
        session,
        pair_user_counts=pair_user_counts,
        language_filter=language_filter,
    )
    logger.info(
        "grammar_breakdown_prefill invalid_stored_pairs=%s (unusable JSON; counted as missing)",
        len(invalid_breakdown_pairs),
    )
    candidates = _fetch_missing_candidates(
        session,
        pair_user_counts=pair_user_counts,
        language_filter=language_filter,
        invalid_breakdown_pairs=invalid_breakdown_pairs,
    )
    public_candidates = _fetch_public_deck_candidates(
        session,
        pair_user_counts=public_pair_user_counts,
        language_filter=language_filter,
        invalid_breakdown_pairs=invalid_breakdown_pairs,
    )

    combo_lemma_card_rows, _total_distinct_lemmas, total_card_rows = _lemma_and_card_counts_missing_by_combo(
        session,
        pair_user_counts=pair_user_counts,
        language_filter=language_filter,
        invalid_breakdown_pairs=invalid_breakdown_pairs,
    )

    ranked: list[tuple[int, str, str, int, int, int]] = []
    seen_ranked: set[tuple[int, str]] = set()
    for lemma_id, target, native in candidates:
        lc = lesson_counts.get((lemma_id, native), 0)
        uc = pair_user_counts.get((target, native), 0)
        ranked.append((lemma_id, target, native, lc, uc, 0))
        seen_ranked.add((lemma_id, native))

    for lemma_id, target, native in public_candidates:
        key = (lemma_id, native)
        if key in seen_ranked:
            continue
        lc = lesson_counts.get((lemma_id, native), 0)
        uc = public_pair_user_counts.get((target, native), 0)
        ranked.append((lemma_id, target, native, lc, uc, 1))
        seen_ranked.add(key)

    # Lowest priority comes last: source=0 (dictionary-visible), source=1 (public-deck enrichment).
    ranked.sort(key=lambda r: (r[5], -r[3], -r[4], r[0]))

    n_candidates = len(ranked)
    batch_n = min(max_items, n_candidates) if n_candidates else 0
    queue_combo_rows = _queue_combo_counts(ranked) if ranked else Counter()
    counts_this_batch = _combo_counts(ranked[:batch_n]) if batch_n else Counter()

    print("=== grammar_breakdown_prefill: start overview ===", flush=True)
    print(_db_target_line(settings.database_url), flush=True)
    if invalid_breakdown_pairs:
        print(
            f"Unusable stored grammar_breakdown row(s) (invalid JSON or shape; same as API not-cached): "
            f"{len(invalid_breakdown_pairs)} distinct (lemma, native) pair(s).",
            flush=True,
        )
    print(
        "Note: cached grammar_breakdown is one per (lemma, native) — many users can share that cache line.",
        flush=True,
    )
    print(
        f"Work queue: {n_candidates} distinct lemma+native pair(s) to generate.",
        flush=True,
    )
    _print_source_mix(ranked)
    _print_combo_breakdown(
        "Per combo — queued rows as target_sentence_lang -> explanation_lang (all sources):",
        queue_combo_rows,
        log_key="queue_rows_by_combo",
    )
    print(
        "Direct dictionary stats only (not public enrichment): user–lemma rows = (user, lemma) "
        "visibility rows with missing/invalid cache, summed cohort-wide.",
        flush=True,
    )
    _print_lemma_vs_card_rows(
        "Per combo — direct dictionary rows as target_sentence_lang -> explanation_lang:",
        combo_lemma_card_rows,
        log_key="lemmas_vs_card_rows_by_combo",
    )
    if batch_n:
        note = (
            f"dry-run prints exactly {batch_n} row(s)"
            if dry_run
            else f"non-dry-run keeps trying until {max_items} success(es); may exceed {batch_n} rows on failures"
        )
        _print_combo_breakdown(
            f"This run (first {batch_n} priority rows) as target_sentence_lang -> explanation_lang ({note}):",
            counts_this_batch,
            log_key="first_batch_per_combo",
        )
    print(
        f"Will process up to {max_items} {'(dry-run listings)' if dry_run else 'successful breakdowns'} "
        f"| dry_run={dry_run}",
        flush=True,
    )
    print("=== grammar_breakdown_prefill: begin items ===", flush=True)
    logger.info(
        "grammar_breakdown_prefill starting: candidates=%s max_items=%s dry_run=%s batch_slots=%s",
        n_candidates,
        max_items,
        dry_run,
        batch_n,
    )

    stats: dict[str, Any] = {
        "candidates": n_candidates,
        "card_rows_missing_breakdown": total_card_rows,
        "processed": 0,
        "filled": 0,
        "errors": 0,
        "dry_run_list_len": 0,
    }

    for lemma_id, target, native, lc, uc, _source in ranked:
        if stats["filled"] >= max_items and not dry_run:
            break
        if dry_run and stats["dry_run_list_len"] >= max_items:
            break

        stats["processed"] += 1
        phrase = _phrase_for_log(session, lemma_id)

        if dry_run:
            print(
                f'[dry-run] "{phrase}" -> {target} | explain={native} | users={uc} | lessons={lc}',
                flush=True,
            )
            logger.info(
                "grammar_breakdown_prefill dry-run: phrase=%r lemma_id=%s target=%s native=%s",
                phrase,
                lemma_id,
                target,
                native,
            )
            stats["dry_run_list_len"] += 1
            continue

        try:
            get_or_create_breakdown(
                session=session,
                lemma_id=lemma_id,
                explanation_language_code=native,
            )
            session.commit()
            stats["filled"] += 1
            print(
                f'"{phrase}" -> {target} | explain={native} | users={uc} | lessons={lc} | OK',
                flush=True,
            )
            logger.info(
                "grammar_breakdown_prefill ok: phrase=%r lemma_id=%s native=%s",
                phrase,
                lemma_id,
                native,
            )
        except Exception as e:
            session.rollback()
            stats["errors"] += 1
            logger.warning(
                "grammar_breakdown_prefill failed phrase=%r lemma_id=%s native=%s: %s",
                phrase,
                lemma_id,
                native,
                e,
            )
            print(
                f'"{phrase}" -> {target} | explain={native} | users={uc} | lessons={lc} | '
                f"ERROR: {type(e).__name__}: {e}",
                file=sys.stderr,
                flush=True,
            )

    return stats


def run_prefill_job(
    *,
    max_items: int = 100,
    languages: list[str] | None = None,
    dry_run: bool = False,
) -> int:
    if languages is not None and len(languages) == 0:
        print("ERROR: languages list must be non-empty when provided", file=sys.stderr)
        return 1
    filter_set: set[str] | None = None
    if languages is not None:
        filter_set = {c.lower() for c in languages}

    # Keep cron output clean: terminal prints concise progress lines; logs only warn/error.
    logging.basicConfig(level=logging.WARNING, format="%(levelname)s %(message)s")
    for noisy_logger in (
        "app.services.grammar_breakdown_service",
        "app.services.grammar_breakdown_card_prefill",
    ):
        logging.getLogger(noisy_logger).setLevel(logging.ERROR)
    try:
        with Session(engine) as session:
            stats = run(
                session,
                max_items=max_items,
                language_filter=filter_set,
                dry_run=dry_run,
            )
        print("=== grammar_breakdown_prefill: end overview ===", flush=True)
        print(
            f"Candidates={stats.get('candidates', 0)} | Processed={stats.get('processed', 0)} | "
            f"Done={stats['filled']} | Failed={stats['errors']} | "
            f"CardRowsMissingBreakdown={stats.get('card_rows_missing_breakdown', 0)} | "
            f"DryRunLines={stats.get('dry_run_list_len', 0)}",
            flush=True,
        )
        logger.info(
            "grammar_breakdown_prefill done: candidates=%s processed=%s card_rows=%s filled=%s errors=%s dry_run_lines=%s",
            stats.get("candidates", 0),
            stats.get("processed", 0),
            stats.get("card_rows_missing_breakdown", 0),
            stats["filled"],
            stats["errors"],
            stats.get("dry_run_list_len", 0),
        )
    except Exception:
        logger.exception("grammar_breakdown_prefill job failed")
        return 1
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Prefill grammar_breakdown cache (eligible user language pairs; priority uses lesson volume)"
    )
    parser.add_argument(
        "--max-items",
        type=int,
        default=100,
        help="Maximum breakdowns to generate this run (default 100)",
    )
    parser.add_argument(
        "--languages",
        nargs="*",
        default=None,
        metavar="CODE",
        help="Only lemmas whose language_code is one of these (e.g. nl jp)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="List prioritized work without calling Gemini",
    )
    args = parser.parse_args()
    if args.languages is not None and len(args.languages) == 0:
        print("ERROR: --languages requires at least one code", file=sys.stderr)
        return 1

    return run_prefill_job(
        max_items=max(1, args.max_items),
        languages=args.languages,
        dry_run=args.dry_run,
    )


if __name__ == "__main__":
    raise SystemExit(main())
