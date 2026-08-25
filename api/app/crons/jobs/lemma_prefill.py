"""
Prefill missing/incomplete lemmas for concept-language combinations.

Candidate unit: (concept_id, language_code) where language_code is a user's learning language and:
- the user has dictionary visibility to the concept (owner/shared/public),
- the lemma for that concept-language is missing or incomplete
  (missing default script text, pronunciation script text, ipa, or description).

Priority:
1) direct dictionary users (desc)
2) public topic name alphabetical (desc)
3) public-topic users as enrichment (desc)
4) concept_id (asc), language_code (asc)

Run from the api/ directory:
  python -m app.crons.jobs.lemma_prefill
  python -m app.crons.jobs.lemma_prefill --topics 12 34
  python -m app.crons.jobs.lemma_prefill --topics "Vocab A1" "Vocab B2"
  python -m app.crons.jobs.lemma_prefill --topics "Vocab A1.*"
  python -m app.crons.runner --job lemma_prefill

On exit or KeyboardInterrupt, prints a token/cost report including implicit cache
(cached_content_token_count) and USD breakdown per published Gemini rates.

Lemma prompts put the static JSON/rules block first in the user message and concept
fields after a delimiter (see ``build_lemma_user_prompt``); run many rows for the same
``--languages`` code in one session to maximize implicit cache hits.
"""

from __future__ import annotations

import argparse
import logging
import sys
import time
from collections import Counter
from typing import Any, Callable
from urllib.parse import urlparse

from sqlalchemy.exc import OperationalError
from sqlalchemy import and_, func, or_, select, true
from sqlmodel import Session

from app.services.lemma_generation_service import run_batch_lemma_generation_sync
from app.services.platform_config import get_gemini_model
from app.services.lemma_generation_usage import (
    LemmaGenerationRunStats,
    print_lemma_generation_run_report,
)
from app.crons.topic_filter import resolve_topic_filter
from app.crons.prefill_controls import PrefillRunContext, filter_by_concept_allowlist
from app.core.config import settings
from app.core.database import engine
from app.services.scheduled_cron_run_service import set_run_summary
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.lemma import Lemma
from app.models.topic import Topic
from app.models.user import User
from app.models.enums import TopicVisibility
from app.services.filter_service import concept_dictionary_visible_for_user
from app.services.lemma_script_service import (
    build_default_script_text_subquery,
    build_pronunciation_script_text_subquery,
)

logger = logging.getLogger(__name__)
GENERATION_ATTEMPTS = 3
GENERATION_RETRY_BACKOFF_SECONDS = 1.0
CANDIDATE_QUERY_ATTEMPTS = 3


def _lemma_is_complete_for_prefill(
    session: Session,
    concept_id: int,
    language_code: str,
) -> bool:
    """True when a lemma row exists and has all required fields (skip generation)."""
    lang = language_code.strip().lower()
    default_text_subquery = build_default_script_text_subquery([lang])
    pronunciation_text_subquery = build_pronunciation_script_text_subquery()
    row = session.exec(
        select(
            Lemma.id,
            default_text_subquery.c.default_text,
            pronunciation_text_subquery.c.pronunciation_text,
            Lemma.ipa,
            Lemma.description,
        )
        .outerjoin(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .outerjoin(
            pronunciation_text_subquery,
            pronunciation_text_subquery.c.lemma_id == Lemma.id,
        )
        .where(
            Lemma.concept_id == concept_id,
            func.lower(Lemma.language_code) == lang,
        )
    ).first()
    if row is None:
        return False
    _lemma_id, default_text, pronunciation_text, ipa, description = row
    if _lemma_id is None:
        return False
    for value in (default_text, pronunciation_text, ipa, description):
        if value is None or str(value).strip() == "":
            return False
    return True


def _exec_rows_with_retry(
    session: Session,
    stmt: Any,
    *,
    label: str,
    max_attempts: int = CANDIDATE_QUERY_ATTEMPTS,
) -> list[Any]:
    last_error: OperationalError | None = None
    for attempt in range(1, max_attempts + 1):
        try:
            return session.exec(stmt).all()
        except OperationalError as e:
            last_error = e
            logger.warning(
                "lemma_prefill DB error during %s (attempt %s/%s): %s",
                label,
                attempt,
                max_attempts,
                e,
            )
            session.rollback()
            if attempt < max_attempts:
                time.sleep(0.5 * attempt)
    if last_error is not None:
        raise last_error
    return []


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


def _candidate_rows(
    session: Session,
    *,
    language_filter: set[str] | None,
    topic_filter: set[int] | None,
) -> list[tuple[int, str, int, int, int]]:
    """
    Returns sorted rows:
      (concept_id, language_code, total_priority_users, direct_users, public_deck_users)
    where:
    - direct_users counts users with concept visibility and language in {learning, native}
    - public_deck_users counts users by learning language for concepts on public topics
      (lower priority tie-breaker only)
    """
    default_text_subquery = build_default_script_text_subquery()
    pronunciation_text_subquery = build_pronunciation_script_text_subquery()
    learning_lang = func.lower(func.trim(User.lang_learning))
    native_lang = func.lower(func.trim(User.lang_native))
    allowed_concepts = None
    if topic_filter is not None:
        allowed_concepts = (
            select(ConceptTopic.concept_id)
            .where(ConceptTopic.topic_id.in_(list(topic_filter)))
            .distinct()
        )

    def _missing_or_incomplete_for(lang_expr: Any) -> Any:
        return and_(
            or_(
                Lemma.id.is_(None),
                default_text_subquery.c.default_text.is_(None),
                func.trim(default_text_subquery.c.default_text) == "",
                pronunciation_text_subquery.c.pronunciation_text.is_(None),
                func.trim(pronunciation_text_subquery.c.pronunciation_text) == "",
                Lemma.ipa.is_(None),
                func.trim(Lemma.ipa) == "",
                Lemma.description.is_(None),
                func.trim(Lemma.description) == "",
            ),
            lang_expr.isnot(None),
            func.trim(lang_expr) != "",
        )

    learning_user_rows = (
        select(
            Concept.id.label("concept_id"),
            learning_lang.label("language_code"),
            User.id.label("user_id"),
        )
        .select_from(User)
        .join(Concept, concept_dictionary_visible_for_user(User.id))
        .outerjoin(
            Lemma,
            and_(
                Lemma.concept_id == Concept.id,
                func.lower(Lemma.language_code) == learning_lang,
            ),
        )
        .outerjoin(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .outerjoin(
            pronunciation_text_subquery,
            pronunciation_text_subquery.c.lemma_id == Lemma.id,
        )
        .where(_missing_or_incomplete_for(learning_lang))
    )
    if allowed_concepts is not None:
        learning_user_rows = learning_user_rows.where(Concept.id.in_(allowed_concepts))
    if language_filter is not None:
        learning_user_rows = learning_user_rows.where(learning_lang.in_(list(language_filter)))

    native_user_rows = (
        select(
            Concept.id.label("concept_id"),
            native_lang.label("language_code"),
            User.id.label("user_id"),
        )
        .select_from(User)
        .join(Concept, concept_dictionary_visible_for_user(User.id))
        .outerjoin(
            Lemma,
            and_(
                Lemma.concept_id == Concept.id,
                func.lower(Lemma.language_code) == native_lang,
            ),
        )
        .outerjoin(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .outerjoin(
            pronunciation_text_subquery,
            pronunciation_text_subquery.c.lemma_id == Lemma.id,
        )
        .where(_missing_or_incomplete_for(native_lang))
    )
    if allowed_concepts is not None:
        native_user_rows = native_user_rows.where(Concept.id.in_(allowed_concepts))
    if language_filter is not None:
        native_user_rows = native_user_rows.where(native_lang.in_(list(language_filter)))

    direct_union = learning_user_rows.union_all(native_user_rows).subquery()
    direct_stmt = (
        select(
            direct_union.c.concept_id,
            direct_union.c.language_code,
            func.count(func.distinct(direct_union.c.user_id)).label("direct_users"),
        )
        .group_by(direct_union.c.concept_id, direct_union.c.language_code)
    )

    public_stmt = (
        select(
            Concept.id,
            learning_lang.label("language_code"),
            func.count(func.distinct(User.id)).label("public_users"),
        )
        .select_from(Concept)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .join(User, true())
        .outerjoin(
            Lemma,
            and_(
                Lemma.concept_id == Concept.id,
                func.lower(Lemma.language_code) == learning_lang,
            ),
        )
        .outerjoin(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .outerjoin(
            pronunciation_text_subquery,
            pronunciation_text_subquery.c.lemma_id == Lemma.id,
        )
        .where(Topic.visibility == TopicVisibility.PUBLIC.value)
        .where(_missing_or_incomplete_for(learning_lang))
        .group_by(Concept.id, learning_lang)
    )
    if allowed_concepts is not None:
        public_stmt = public_stmt.where(Concept.id.in_(allowed_concepts))
    if language_filter is not None:
        public_stmt = public_stmt.where(learning_lang.in_(list(language_filter)))

    direct_counts: dict[tuple[int, str], int] = {}
    for concept_id_raw, language_code_raw, count_raw in _exec_rows_with_retry(
        session,
        direct_stmt,
        label="direct candidate aggregation",
    ):
        if concept_id_raw is None:
            continue
        language_code = str(language_code_raw or "").strip().lower()
        if not language_code:
            continue
        direct_counts[(int(concept_id_raw), language_code)] = int(count_raw or 0)

    public_counts: dict[tuple[int, str], int] = {}
    try:
        public_rows = _exec_rows_with_retry(
            session,
            public_stmt,
            label="public candidate aggregation",
        )
    except OperationalError:
        # Keep the cron useful even if enrichment query is too heavy/fragile.
        logger.warning(
            "lemma_prefill continuing without public-topic enrichment after repeated DB failures"
        )
        public_rows = []
    for concept_id_raw, language_code_raw, count_raw in public_rows:
        if concept_id_raw is None:
            continue
        language_code = str(language_code_raw or "").strip().lower()
        if not language_code:
            continue
        public_counts[(int(concept_id_raw), language_code)] = int(count_raw or 0)

    out: list[tuple[int, str, int, int, int]] = []
    keys = set(direct_counts.keys()) | set(public_counts.keys())
    for concept_id, language_code in keys:
        direct_users = int(direct_counts.get((concept_id, language_code), 0))
        public_users = int(public_counts.get((concept_id, language_code), 0))
        total_priority_users = direct_users + public_users
        if total_priority_users <= 0:
            continue
        out.append((concept_id, language_code, total_priority_users, direct_users, public_users))

    topic_name_by_concept: dict[int, str] = {}
    if out:
        concept_ids = {concept_id for concept_id, _, _, _, _ in out}
        for concept_id_raw, topic_name_raw in _exec_rows_with_retry(
            session,
            (
                select(
                    Concept.id,
                    func.max(func.lower(func.trim(Topic.name))),
                )
                .select_from(Concept)
                .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
                .join(Topic, Topic.id == ConceptTopic.topic_id)
                .where(Concept.id.in_(concept_ids))
                .where(
                    Topic.id.in_(list(topic_filter))
                    if topic_filter is not None
                    else Topic.visibility == TopicVisibility.PUBLIC.value
                )
                .group_by(Concept.id)
            ),
            label="topic name lookup for candidate ordering",
        ):
            if concept_id_raw is None:
                continue
            topic_name_by_concept[int(concept_id_raw)] = (topic_name_raw or "").strip().lower()

    # Priority (stable sorts, least significant first):
    # 1) direct users (learning/native with real concept visibility)
    # 2) public topic name alphabetical (desc)
    # 3) public-topic users (learning language only) as lowest-priority enrichment
    # 4) stable tie-breakers
    out.sort(key=lambda r: r[1])
    out.sort(key=lambda r: r[0])
    out.sort(key=lambda r: r[4], reverse=True)
    out.sort(key=lambda r: topic_name_by_concept.get(r[0], ""), reverse=True)
    out.sort(key=lambda r: r[3], reverse=True)
    return out


def count_prefill_candidates(
    session: Session,
    *,
    language_filter: set[str] | None,
    concept_ids_allowlist: set[int] | None,
    skip_existing_lemmas: bool = False,
) -> int:
    """Count lemma prefill work items after admin concept + language filters."""
    candidates = _candidate_rows(
        session,
        language_filter=language_filter,
        topic_filter=None,
    )
    candidates = filter_by_concept_allowlist(
        candidates,
        concept_ids_allowlist,
        lambda row: row[0],
    )
    if not skip_existing_lemmas:
        return len(candidates)
    return sum(
        1
        for concept_id, language_code, *_rest in candidates
        if not _lemma_is_complete_for_prefill(session, concept_id, language_code)
    )


def _language_priority_order(
    rows: list[tuple[int, str, int, int, int]],
) -> list[tuple[str, int, int, int]]:
    """
    Languages in generation order: first appearance in the already-prioritized
    candidate queue (direct users → public topic name → public users → ids).

    Returns (language_code, candidate_count, first_direct_users, first_public_users).
    """
    lang_counts: Counter[str] = Counter()
    first_metrics: dict[str, tuple[int, int]] = {}
    order: list[str] = []
    for _cid, lang, _total, direct_users, public_users in rows:
        lang_counts[lang] += 1
        if lang not in first_metrics:
            first_metrics[lang] = (int(direct_users), int(public_users))
            order.append(lang)
    return [
        (lang, lang_counts[lang], first_metrics[lang][0], first_metrics[lang][1])
        for lang in order
    ]


def _print_language_breakdown(rows: list[tuple[int, str, int, int, int]]) -> None:
    ranked = _language_priority_order(rows)
    if not ranked:
        print("Candidates per language: (none)", flush=True)
        logger.info("lemma_prefill candidates_per_language: empty")
        return
    print(
        "Candidates per language (generation order — direct users, then public "
        "topic name, then public-deck users):",
        flush=True,
    )
    payload: dict[str, dict[str, int]] = {}
    for rank, (lang, count, direct_users, public_users) in enumerate(ranked, start=1):
        payload[lang] = {
            "rank": rank,
            "count": count,
            "first_direct_users": direct_users,
            "first_public_users": public_users,
        }
        print(
            f"  {rank}. {lang}: {count} "
            f"(first candidate direct={direct_users} public={public_users})",
            flush=True,
        )
    logger.info("lemma_prefill candidates_per_language: %s", payload)


def run(
    session: Session,
    *,
    max_items: int,
    language_filter: set[str] | None,
    topic_filter: set[int] | None,
    dry_run: bool,
    cost_stats: LemmaGenerationRunStats | None = None,
    concept_ids_allowlist: set[int] | None = None,
    run_context: PrefillRunContext | None = None,
    skip_existing_lemmas: bool = False,
) -> dict[str, Any]:
    ctx = run_context or PrefillRunContext()
    candidates = _candidate_rows(
        session,
        language_filter=language_filter,
        topic_filter=topic_filter,
    )
    candidates = filter_by_concept_allowlist(
        candidates,
        concept_ids_allowlist,
        lambda row: row[0],
    )
    if skip_existing_lemmas:
        n_candidates = count_prefill_candidates(
            session,
            language_filter=language_filter,
            concept_ids_allowlist=concept_ids_allowlist,
            skip_existing_lemmas=True,
        )
    else:
        n_candidates = len(candidates)

    print("=== lemma_prefill: start overview ===", flush=True)
    print(_db_target_line(settings.database_url), flush=True)
    print(f"Lemma model: {get_gemini_model()}", flush=True)
    print(f"Candidates: {n_candidates}", flush=True)
    if topic_filter is not None:
        topic_ids = ", ".join(str(topic_id) for topic_id in sorted(topic_filter))
        print(f"Topic filter: {topic_ids}", flush=True)
    _print_language_breakdown(candidates)
    print(
        f"Processing mode: {'dry-run' if dry_run else 'generate'}",
        flush=True,
    )
    print(
        f"Max items: {max_items} {'(listings)' if dry_run else '(successful generations)'} "
        f"| dry_run={dry_run}",
        flush=True,
    )
    print("=== lemma_prefill: begin items ===", flush=True)
    logger.info(
        "lemma_prefill starting: candidates=%s max_items=%s dry_run=%s topic_filter=%s",
        n_candidates,
        max_items,
        dry_run,
        sorted(topic_filter) if topic_filter is not None else None,
    )

    stats: dict[str, Any] = {
        "candidates": n_candidates,
        "processed": 0,
        "filled": 0,
        "errors": 0,
        "skipped": 0,
        "dry_run_list_len": 0,
    }
    filled_by_lang: Counter[str] = Counter()

    for concept_id, language_code, eligible_users, direct_users, public_users in candidates:
        if ctx.cancelled():
            stats["cancelled"] = True
            print("Cancelled by request.", flush=True)
            break
        if not dry_run and stats["filled"] >= max_items:
            break
        if not dry_run and stats["errors"] >= max_items:
            logger.warning(
                "lemma_prefill stopping after %s failed generations (max_items=%s)",
                stats["errors"],
                max_items,
            )
            break
        if dry_run and stats["dry_run_list_len"] >= max_items:
            break

        stats["processed"] += 1

        try:
            concept_row = session.exec(
                select(
                    Concept.term,
                    Concept.description,
                    Concept.attribution,
                ).where(Concept.id == concept_id)
            ).first()
        except OperationalError as e:
            logger.warning(
                "lemma_prefill DB error reading concept_id=%s (attempt 1): %s",
                concept_id,
                e,
            )
            session.rollback()
            try:
                concept_row = session.exec(
                    select(
                        Concept.term,
                        Concept.description,
                        Concept.attribution,
                    ).where(Concept.id == concept_id)
                ).first()
            except OperationalError as retry_error:
                stats["errors"] += 1
                print(
                    f'concept_id={concept_id} -> {language_code} | users={eligible_users} | '
                    f"ERROR: database connection dropped while reading concept: {retry_error}",
                    file=sys.stderr,
                    flush=True,
                )
                logger.warning(
                    "lemma_prefill DB error reading concept_id=%s (attempt 2): %s",
                    concept_id,
                    retry_error,
                )
                session.rollback()
                continue

        # End read-only transaction before potentially long LLM call so the session
        # does not hold a stale connection across 60s+ external requests.
        session.rollback()

        if skip_existing_lemmas and _lemma_is_complete_for_prefill(
            session, concept_id, language_code
        ):
            stats["skipped"] += 1
            logger.info(
                "lemma_prefill skipped concept_id=%s language=%s: complete lemma exists",
                concept_id,
                language_code,
            )
            continue

        if concept_row is None:
            stats["skipped"] += 1
            logger.warning("lemma_prefill skipped concept_id=%s: concept missing", concept_id)
            continue

        concept_term_raw, concept_description, concept_attribution = concept_row
        concept_term = (concept_term_raw or "").strip() or "(empty concept term)"
        if dry_run:
            print(
                f'[dry-run] "{concept_term}" -> {language_code} | users={eligible_users}',
                flush=True,
            )
            logger.info(
                "lemma_prefill dry-run: concept_id=%s language=%s eligible_users=%s direct_users=%s public_users=%s",
                concept_id,
                language_code,
                eligible_users,
                direct_users,
                public_users,
            )
            stats["dry_run_list_len"] += 1
            continue

        try:
            generated_count = 0
            for attempt in range(1, GENERATION_ATTEMPTS + 1):
                logger.info(
                    "lemma_prefill generating concept_id=%s term=%r language=%s attempt=%s/%s",
                    concept_id,
                    concept_term,
                    language_code,
                    attempt,
                    GENERATION_ATTEMPTS,
                )
                response = run_batch_lemma_generation_sync(
                    term=concept_term,
                    target_language_codes=[language_code],
                    description=concept_description,
                    attribution=concept_attribution,
                    concept_id=concept_id,
                    user_id=None,
                    notify_card_ready=False,
                    generate_audio=False,
                    schedule_grammar_breakdown_prefill_enabled=False,
                    replace_existing=not skip_existing_lemmas,
                )
                if cost_stats is not None and response.total_token_usage:
                    cost_stats.add_batch_total_usage(response.total_token_usage)
                generated_count = len(response.lemmas or [])
                if generated_count > 0:
                    break
                if attempt < GENERATION_ATTEMPTS:
                    logger.warning(
                        "lemma_prefill empty generation concept_id=%s language=%s attempt=%s/%s; retrying",
                        concept_id,
                        language_code,
                        attempt,
                        GENERATION_ATTEMPTS,
                    )
                    time.sleep(GENERATION_RETRY_BACKOFF_SECONDS * attempt)

            if generated_count > 0:
                stats["filled"] += 1
                filled_by_lang[language_code] += 1
                if cost_stats is not None:
                    cost_stats.lemmas_generated += generated_count
                print(
                    f'"{concept_term}" -> {language_code} | users={eligible_users} | OK',
                    flush=True,
                )
            else:
                stats["errors"] += 1
                print(
                    f'concept_id={concept_id} "{concept_term}" -> {language_code} | '
                    f"users={eligible_users} | ERROR: generation returned no lemmas",
                    file=sys.stderr,
                    flush=True,
                )
                logger.warning(
                    "lemma_prefill failed concept_id=%s language=%s: generated zero lemmas after %s attempts",
                    concept_id,
                    language_code,
                    GENERATION_ATTEMPTS,
                )
        except Exception as e:
            stats["errors"] += 1
            print(
                f'concept_id={concept_id} "{concept_term}" -> {language_code} | '
                f"users={eligible_users} | ERROR: {type(e).__name__}: {e}",
                file=sys.stderr,
                flush=True,
            )
            logger.warning(
                "lemma_prefill failed concept_id=%s language=%s: %s",
                concept_id,
                language_code,
                e,
            )

    set_run_summary(
        f"filled={stats['filled']} failed={stats['errors']}",
        ", ".join(f"{lang} {n}" for lang, n in filled_by_lang.most_common()) or None,
    )
    return stats


def run_prefill_job(
    *,
    max_items: int = 100,
    languages: list[str] | None = None,
    topics: list[str | int] | None = None,
    dry_run: bool = False,
    concept_ids_allowlist: set[int] | None = None,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    skip_existing_lemmas: bool = False,
) -> int:
    if languages is not None and len(languages) == 0:
        print("ERROR: languages list must be non-empty when provided", file=sys.stderr)
        return 1
    if topics is not None and len(topics) == 0:
        print("ERROR: topics list must be non-empty when provided", file=sys.stderr)
        return 1
    if not dry_run and not (settings.google_gemini_api_key or "").strip():
        print(
            "ERROR: GOOGLE_GEMINI_API_KEY is not configured; skipping lemma_prefill",
            file=sys.stderr,
            flush=True,
        )
        logger.error("lemma_prefill aborted: Google Gemini API key not configured")
        return 1
    filter_set: set[str] | None = None
    if languages is not None:
        filter_set = {c.lower() for c in languages}
    topic_filter_set: set[int] | None = None
    if topics is not None:
        try:
            with Session(engine) as session:
                topic_filter_set = resolve_topic_filter(session, topics)
        except ValueError as e:
            print(f"ERROR: {e}", file=sys.stderr)
            return 1

    # Keep cron terminal output clean: only warnings/errors from Python logging.
    logging.basicConfig(level=logging.WARNING, format="%(levelname)s %(message)s")
    # Silence verbose service logs during bulk generation; cron prints its own concise lines.
    for noisy_logger in (
        "app.api.v1.endpoints.lemma_generation",
        "app.services.lemma_generation_service",
        "app.services.audio_service",
        "app.services.lemma_service",
        "app.services.grammar_breakdown_card_prefill",
        "app.services.grammar_breakdown_service",
    ):
        logging.getLogger(noisy_logger).setLevel(logging.ERROR)
    cost_stats = LemmaGenerationRunStats()
    run_context = PrefillRunContext(should_cancel=should_cancel, log_line=log_line)
    exit_code = 0
    started = time.monotonic()
    try:
        with Session(engine) as session:
            stats = run(
                session,
                max_items=max_items,
                language_filter=filter_set,
                topic_filter=topic_filter_set,
                dry_run=dry_run,
                cost_stats=cost_stats if not dry_run else None,
                concept_ids_allowlist=concept_ids_allowlist,
                run_context=run_context,
                skip_existing_lemmas=skip_existing_lemmas,
            )
        duration_s = time.monotonic() - started
        print("=== lemma_prefill: end overview ===", flush=True)
        print(
            f"Candidates={stats.get('candidates', 0)} | Processed={stats.get('processed', 0)} | "
            f"Done={stats.get('filled', 0)} | Failed={stats.get('errors', 0)} | "
            f"Skipped={stats.get('skipped', 0)} | DryRunLines={stats.get('dry_run_list_len', 0)}",
            flush=True,
        )
        logger.info(
            "lemma_prefill done: candidates=%s processed=%s filled=%s errors=%s skipped=%s "
            "dry_run_lines=%s duration_s=%.3f",
            stats.get("candidates", 0),
            stats.get("processed", 0),
            stats.get("filled", 0),
            stats.get("errors", 0),
            stats.get("skipped", 0),
            stats.get("dry_run_list_len", 0),
            duration_s,
        )
    except KeyboardInterrupt:
        cost_stats.interrupted = True
        logger.warning("Interrupted by user (KeyboardInterrupt)")
        exit_code = 130
    except Exception:
        logger.exception("lemma_prefill job failed")
        exit_code = 1
    finally:
        if not dry_run:
            print_lemma_generation_run_report(cost_stats)
    return exit_code


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Prefill missing/incomplete lemmas prioritized by eligible users",
    )
    parser.add_argument(
        "--max-items",
        type=int,
        default=100,
        help="Maximum successful lemma generations this run (default 100)",
    )
    parser.add_argument(
        "--languages",
        nargs="*",
        default=None,
        metavar="CODE",
        help="Only candidates for these learning language codes (e.g. nl jp)",
    )
    parser.add_argument(
        "--topics",
        nargs="*",
        default=None,
        metavar="ID_OR_NAME",
        help='Only concepts on these topics (numeric id, exact name, or regex, e.g. 12 "Vocab A1" "Vocab A1.*")',
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="List prioritized work without generating lemmas",
    )
    args = parser.parse_args()
    if args.languages is not None and len(args.languages) == 0:
        print("ERROR: --languages requires at least one code", file=sys.stderr)
        return 1
    if args.topics is not None and len(args.topics) == 0:
        print("ERROR: --topics requires at least one id or name", file=sys.stderr)
        return 1
    return run_prefill_job(
        max_items=max(1, args.max_items),
        languages=args.languages,
        topics=args.topics,
        dry_run=args.dry_run,
    )


if __name__ == "__main__":
    raise SystemExit(main())
