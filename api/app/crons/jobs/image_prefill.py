"""
Prefill missing concept images (assets/{concept_id}.jpg on disk).

Candidate unit: concept_id where:
- the concept has a non-empty term,
- no image file exists yet,
- at least one user has dictionary visibility to the concept.

Generation uses the same path as the app (generate-preview prompt + Imagen save):
``generate_concept_image_logic`` with topic context from all linked topics (drawer behaviour).

Priority:
1) concepts on --topics first (when provided; use --topics-only to restrict to those topics only)
2) direct dictionary users (desc)
3) matching topic name alphabetical (desc)
4) concept_id (asc)

Run from the api/ directory:
  python -m app.crons.jobs.image_prefill
  python -m app.crons.jobs.image_prefill --topics 12 "Oxford A1"
  python -m app.crons.jobs.image_prefill --topics 12 --topics-only
  python -m app.crons.runner --job image_prefill

On exit or KeyboardInterrupt, prints cost report (Imagen per-image; no text-token cache).

Writes to ASSETS_PATH (e.g. Railway volume /data/assets). Does not fall back to repo assets/.

Locally with ASSETS_PATH=/data/assets in api/.env, the job auto-runs on Railway via SSH
(``railway run`` does not mount volumes). Or use the wrapper script:

  ./scripts/run_image_prefill_on_railway.sh --max-items 50
  python -m app.crons.jobs.image_prefill --on-railway --max-items 50
"""

from __future__ import annotations

import argparse
import logging
import sys
import time
from typing import Any
from urllib.parse import urlparse

from sqlalchemy import func, select
from sqlalchemy.exc import OperationalError
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.topic import Topic
from app.models.user import User
from app.schemas.concept import GenerateImageRequest
from app.services.filter_service import concept_dictionary_visible_for_user
from app.utils.assets_utils import ensure_concept_assets_directory, reset_assets_directory_cache
from app.utils.railway_remote import (
    run_via_railway_ssh,
    should_delegate_to_railway_ssh,
    strip_railway_cli_flags,
)
from app.services.image_service import (
    generate_concept_image_logic,
    get_concept_image_path,
    get_concept_ids_with_images,
)
from app.services.lemma_generation_usage import (
    LemmaGenerationRunStats,
    print_lemma_generation_run_report,
)

logger = logging.getLogger(__name__)
GENERATION_ATTEMPTS = 3
GENERATION_RETRY_BACKOFF_SECONDS = 1.0
CANDIDATE_QUERY_ATTEMPTS = 3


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
                "image_prefill DB error during %s (attempt %s/%s): %s",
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


def _resolve_topic_filter(session: Session, topics: list[str | int]) -> set[int]:
    """Resolve topic ids and case-insensitive exact names to topic ids."""
    resolved: set[int] = set()
    unknown_ids: list[int] = []
    unknown_names: list[str] = []

    for raw in topics:
        token = str(raw).strip()
        if not token:
            continue
        if token.isdigit():
            topic_id = int(token)
            if session.get(Topic, topic_id) is None:
                unknown_ids.append(topic_id)
                continue
            resolved.add(topic_id)
            continue

        matches = session.exec(
            select(Topic.id).where(func.lower(func.trim(Topic.name)) == token.lower())
        ).all()
        if not matches:
            unknown_names.append(token)
            continue
        resolved.update(int(row[0]) for row in matches if row[0] is not None)

    if unknown_ids or unknown_names:
        parts: list[str] = []
        if unknown_ids:
            parts.append(f"unknown topic id(s): {', '.join(str(i) for i in unknown_ids)}")
        if unknown_names:
            parts.append(f"unknown topic name(s): {', '.join(repr(n) for n in unknown_names)}")
        raise ValueError("; ".join(parts))

    if not resolved:
        raise ValueError("topics list did not resolve to any topic ids")

    return resolved


def _format_topics_overview(session: Session, topic_ids: set[int]) -> str:
    parts: list[str] = []
    for topic_id in sorted(topic_ids):
        topic = session.get(Topic, topic_id)
        if topic is None:
            parts.append(str(topic_id))
        else:
            parts.append(f"{topic_id} ({topic.name})")
    return ", ".join(parts)


def _concept_ids_on_topics(
    session: Session,
    concept_ids: set[int],
    topic_ids: set[int],
) -> set[int]:
    if not concept_ids or not topic_ids:
        return set()
    rows = _exec_rows_with_retry(
        session,
        select(ConceptTopic.concept_id)
        .where(ConceptTopic.concept_id.in_(list(concept_ids)))
        .where(ConceptTopic.topic_id.in_(list(topic_ids))),
        label="priority topic membership",
    )
    return {int(row[0]) for row in rows if row[0] is not None}


def _candidate_rows(
    session: Session,
    *,
    topics_only: set[int] | None,
    priority_topics: set[int] | None,
) -> list[tuple[int, str, int]]:
    """
    Returns sorted rows: (concept_id, term, direct_users).
    """
    ids_with_images = get_concept_ids_with_images()
    allowed_concepts = None
    if topics_only is not None:
        allowed_concepts = (
            select(ConceptTopic.concept_id)
            .where(ConceptTopic.topic_id.in_(list(topics_only)))
            .distinct()
        )

    direct_stmt = (
        select(
            Concept.id.label("concept_id"),
            Concept.term.label("term"),
            func.count(func.distinct(User.id)).label("direct_users"),
        )
        .select_from(User)
        .join(Concept, concept_dictionary_visible_for_user(User.id))
        .where(func.trim(Concept.term) != "")
        .group_by(Concept.id, Concept.term)
    )
    if allowed_concepts is not None:
        direct_stmt = direct_stmt.where(Concept.id.in_(allowed_concepts))

    direct_counts: dict[int, tuple[str, int]] = {}
    for concept_id_raw, term_raw, count_raw in _exec_rows_with_retry(
        session,
        direct_stmt,
        label="direct candidate aggregation",
    ):
        if concept_id_raw is None:
            continue
        concept_id = int(concept_id_raw)
        if concept_id in ids_with_images:
            continue
        if get_concept_image_path(concept_id).exists():
            ids_with_images.add(concept_id)
            continue
        term = (term_raw or "").strip() or "(empty concept term)"
        direct_counts[concept_id] = (term, int(count_raw or 0))

    out: list[tuple[int, str, int]] = [
        (concept_id, term, users) for concept_id, (term, users) in direct_counts.items() if users > 0
    ]

    topic_name_by_concept: dict[int, str] = {}
    on_priority_topics: set[int] = set()
    if out:
        concept_ids = {concept_id for concept_id, _, _ in out}
        if priority_topics is not None:
            on_priority_topics = _concept_ids_on_topics(session, concept_ids, priority_topics)
        topic_ids_for_name = priority_topics if priority_topics is not None else None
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
                    Topic.id.in_(list(topic_ids_for_name))
                    if topic_ids_for_name is not None
                    else Topic.visibility == TopicVisibility.PUBLIC.value
                )
                .group_by(Concept.id)
            ),
            label="topic name lookup for candidate ordering",
        ):
            if concept_id_raw is None:
                continue
            topic_name_by_concept[int(concept_id_raw)] = (topic_name_raw or "").strip().lower()

    out.sort(key=lambda r: r[0])
    out.sort(key=lambda r: topic_name_by_concept.get(r[0], ""), reverse=True)
    out.sort(key=lambda r: r[2], reverse=True)
    if priority_topics is not None:
        out.sort(key=lambda r: 0 if r[0] in on_priority_topics else 1)
    return out


def run(
    session: Session,
    *,
    max_items: int,
    topics_only: set[int] | None,
    priority_topics: set[int] | None,
    dry_run: bool,
    cost_stats: LemmaGenerationRunStats | None = None,
) -> dict[str, Any]:
    candidates = _candidate_rows(
        session,
        topics_only=topics_only,
        priority_topics=priority_topics,
    )
    n_candidates = len(candidates)

    print("=== image_prefill: start overview ===", flush=True)
    print(_db_target_line(settings.database_url), flush=True)
    print(f"Candidates: {n_candidates}", flush=True)
    if priority_topics is not None:
        print(
            f"Priority topics: {_format_topics_overview(session, priority_topics)}",
            flush=True,
        )
        if topics_only is not None:
            print("Topics mode: only concepts on listed topics", flush=True)
        else:
            print("Topics mode: prioritize listed topics, then all other candidates", flush=True)
    print(
        f"Processing mode: {'dry-run' if dry_run else 'generate'}",
        flush=True,
    )
    print(
        f"Max items: {max_items} {'(listings)' if dry_run else '(successful generations)'} "
        f"| dry_run={dry_run}",
        flush=True,
    )
    print("=== image_prefill: begin items ===", flush=True)
    logger.info(
        "image_prefill starting: candidates=%s max_items=%s dry_run=%s "
        "priority_topics=%s topics_only=%s",
        n_candidates,
        max_items,
        dry_run,
        sorted(priority_topics) if priority_topics is not None else None,
        sorted(topics_only) if topics_only is not None else None,
    )

    stats: dict[str, Any] = {
        "candidates": n_candidates,
        "processed": 0,
        "filled": 0,
        "errors": 0,
        "dry_run_list_len": 0,
    }

    for concept_id, concept_term, eligible_users in candidates:
        if stats["filled"] >= max_items and not dry_run:
            break
        if dry_run and stats["dry_run_list_len"] >= max_items:
            break

        stats["processed"] += 1

        if dry_run:
            print(
                f'[dry-run] "{concept_term}" (concept_id={concept_id}) | users={eligible_users}',
                flush=True,
            )
            stats["dry_run_list_len"] += 1
            continue

        session.rollback()
        request = GenerateImageRequest(concept_id=concept_id)
        generated = False
        item_label = stats["processed"]
        for attempt in range(1, GENERATION_ATTEMPTS + 1):
            print(
                f"[item {item_label}] Generating image concept_id={concept_id} "
                f'term="{concept_term}" eligible_users={eligible_users} '
                f"attempt={attempt}/{GENERATION_ATTEMPTS}",
                flush=True,
            )
            logger.info(
                "image_prefill generating concept_id=%s term=%r eligible_users=%s attempt=%s/%s",
                concept_id,
                concept_term,
                eligible_users,
                attempt,
                GENERATION_ATTEMPTS,
            )
            token_usage: dict[str, Any] = {}
            try:
                with Session(engine) as work_session:
                    generate_concept_image_logic(
                        work_session,
                        request,
                        captured_usage=token_usage,
                    )
                    work_session.commit()
                image_path = get_concept_image_path(concept_id)
                if image_path.exists():
                    generated = True
                    if cost_stats is not None and token_usage:
                        cost_stats.add_imagen_usage(token_usage)
                    print(
                        f"[item {item_label}] OK concept_id={concept_id} saved {image_path} "
                        f"({stats['filled'] + 1}/{max_items} successful this run)",
                        flush=True,
                    )
                    logger.info(
                        "image_prefill OK concept_id=%s path=%s filled=%s/%s",
                        concept_id,
                        image_path,
                        stats["filled"] + 1,
                        max_items,
                    )
                    break
                print(
                    f"[item {item_label}] WARN concept_id={concept_id} commit succeeded "
                    f"but file missing at {image_path}",
                    flush=True,
                )
                logger.warning(
                    "image_prefill missing file after generation concept_id=%s path=%s",
                    concept_id,
                    image_path,
                )
            except Exception as e:
                print(
                    f"[item {item_label}] ERROR concept_id={concept_id} attempt={attempt}/"
                    f"{GENERATION_ATTEMPTS}: {e}",
                    flush=True,
                )
                logger.warning(
                    "image_prefill failed concept_id=%s attempt=%s/%s: %s",
                    concept_id,
                    attempt,
                    GENERATION_ATTEMPTS,
                    e,
                )
                if attempt < GENERATION_ATTEMPTS:
                    time.sleep(GENERATION_RETRY_BACKOFF_SECONDS * attempt)

        if generated:
            stats["filled"] += 1
            if cost_stats is not None:
                cost_stats.lemmas_generated += 1
        else:
            stats["errors"] += 1
            print(
                f"[item {item_label}] FAILED concept_id={concept_id} term={concept_term!r} "
                f"eligible_users={eligible_users} after {GENERATION_ATTEMPTS} attempts",
                file=sys.stderr,
                flush=True,
            )

    return stats


def run_prefill_job(
    *,
    max_items: int = 100,
    topics: list[str | int] | None = None,
    topics_only: bool = False,
    dry_run: bool = False,
    assets_path: str | None = None,
) -> int:
    if topics is not None and len(topics) == 0:
        print("ERROR: topics list must be non-empty when provided", file=sys.stderr)
        return 1
    priority_topics_set: set[int] | None = None
    topics_only_set: set[int] | None = None
    if topics is not None:
        try:
            with Session(engine) as session:
                priority_topics_set = _resolve_topic_filter(session, topics)
                if topics_only:
                    topics_only_set = priority_topics_set
        except ValueError as e:
            print(f"ERROR: {e}", file=sys.stderr)
            return 1

    if assets_path is not None:
        import os

        os.environ["ASSETS_PATH"] = assets_path.strip()
        reset_assets_directory_cache()
        from app.core import config as config_module

        config_module.settings.assets_path = assets_path.strip()

    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    logging.getLogger(__name__).setLevel(logging.INFO)
    for noisy_logger in (
        "app.services.image_service",
        "app.api.v1.endpoints.concept_image",
    ):
        logging.getLogger(noisy_logger).setLevel(logging.ERROR)

    try:
        assets_root = ensure_concept_assets_directory()
    except OSError as e:
        print(f"ERROR: {e}", file=sys.stderr)
        print(
            "Unset ASSETS_PATH in api/.env for local-only assets, or run on Railway:\n"
            "  ./scripts/run_image_prefill_on_railway.sh\n"
            "  python -m app.crons.jobs.image_prefill --on-railway",
            file=sys.stderr,
        )
        return 1

    cost_stats = LemmaGenerationRunStats()
    exit_code = 0
    try:
        with Session(engine) as session:
            stats = run(
                session,
                max_items=max_items,
                topics_only=topics_only_set,
                priority_topics=priority_topics_set,
                dry_run=dry_run,
                cost_stats=cost_stats if not dry_run else None,
            )
        print("=== image_prefill: end overview ===", flush=True)
        print(f"Assets directory: {assets_root}", flush=True)
        print(
            f"Candidates={stats.get('candidates', 0)} | Processed={stats.get('processed', 0)} | "
            f"Done={stats.get('filled', 0)} | Failed={stats.get('errors', 0)} | "
            f"DryRunLines={stats.get('dry_run_list_len', 0)}",
            flush=True,
        )
        logger.info(
            "image_prefill done: candidates=%s processed=%s filled=%s errors=%s dry_run_lines=%s",
            stats.get("candidates", 0),
            stats.get("processed", 0),
            stats.get("filled", 0),
            stats.get("errors", 0),
            stats.get("dry_run_list_len", 0),
        )
    except KeyboardInterrupt:
        cost_stats.interrupted = True
        logger.warning("Interrupted by user (KeyboardInterrupt)")
        exit_code = 130
    except Exception:
        logger.exception("image_prefill job failed")
        exit_code = 1
    finally:
        if not dry_run:
            print_lemma_generation_run_report(cost_stats, title="image_prefill")
    return exit_code


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Prefill missing concept images prioritized by eligible dictionary users",
    )
    parser.add_argument(
        "--max-items",
        type=int,
        default=100,
        help="Maximum successful image generations this run (default 100)",
    )
    parser.add_argument(
        "--topics",
        nargs="+",
        default=None,
        metavar="ID_OR_NAME",
        help="Prioritize concepts on these topics (numeric id or exact name); "
        "use with --topics-only to restrict to them",
    )
    parser.add_argument(
        "--topics-only",
        action="store_true",
        help="With --topics, only process concepts on those topics (default: prioritize first)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="List prioritized work without generating images",
    )
    parser.add_argument(
        "--assets-path",
        default=None,
        metavar="DIR",
        help="Override ASSETS_PATH for this run (must be writable; e.g. Railway volume mount)",
    )
    parser.add_argument(
        "--on-railway",
        action="store_true",
        help="Run via railway ssh on the linked service (volume at ASSETS_PATH)",
    )
    parser.add_argument(
        "--local-only",
        action="store_true",
        help="Do not auto-delegate to Railway when ASSETS_PATH is not writable locally",
    )
    parser.add_argument(
        "--railway-service",
        default=None,
        metavar="NAME",
        help="Railway service with the assets volume (default: linked service or RAILWAY_ASSETS_SERVICE)",
    )
    args = parser.parse_args()
    if args.topics_only and args.topics is None:
        print("ERROR: --topics-only requires --topics", file=sys.stderr)
        return 1

    if should_delegate_to_railway_ssh(
        local_only=args.local_only,
        force_on_railway=args.on_railway,
    ):
        return run_via_railway_ssh(
            "app.crons.jobs.image_prefill",
            strip_railway_cli_flags(sys.argv[1:]),
            service=args.railway_service,
        )

    return run_prefill_job(
        max_items=max(1, args.max_items),
        topics=args.topics,
        topics_only=args.topics_only,
        dry_run=args.dry_run,
        assets_path=args.assets_path,
    )


if __name__ == "__main__":
    raise SystemExit(main())
