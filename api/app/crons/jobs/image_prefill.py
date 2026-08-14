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
  python -m app.crons.jobs.image_prefill --topics 12 "Vocab A1"
  python -m app.crons.jobs.image_prefill --topics "Vocab A1.*"
  python -m app.crons.jobs.image_prefill --topics 12 --topics-only
  python -m app.crons.runner --job image_prefill

On exit or KeyboardInterrupt, prints a concise summary (counts + cost). Per-image failures
are logged and the run continues with the next candidate.

Writes to R2 when object storage is configured; otherwise ASSETS_PATH
(e.g. Railway volume /data/assets). Does not fall back to repo assets/.

Locally with ASSETS_PATH=/data/assets in api/.env, the job auto-runs on Railway via SSH
(``railway run`` does not mount volumes). Or use the wrapper script:

  ./scripts/run_image_prefill_on_railway.sh --max-items 50
  python -m app.crons.jobs.image_prefill --on-railway --max-items 50
"""

from __future__ import annotations

import argparse
import logging
import os
import sys
import time
from typing import Any, Callable
from urllib.parse import urlparse

from sqlalchemy import func, select
from sqlalchemy.exc import OperationalError
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.crons.topic_filter import (
    concept_ids_on_topics,
    format_topics_overview,
    resolve_topic_filter,
)
from app.crons.prefill_controls import PrefillRunContext, filter_by_concept_allowlist, run_with_cancel_poll, sleep_with_cancel
from app.models.enums import TopicVisibility
from app.models.topic import Topic
from app.models.user import User
from app.schemas.concept import GenerateImageRequest
from app.services.filter_service import concept_dictionary_visible_for_user
from app.utils.assets_utils import ensure_concept_assets_directory, reset_assets_directory_cache
from app.utils.railway_remote import (
    ARCHIPELAGO_RAILWAY_REMOTE_ENV,
    is_railway_runtime,
    run_via_railway_ssh,
    should_delegate_to_railway_ssh,
    strip_railway_cli_flags,
)
from app.services.object_storage import object_storage_enabled
from app.services.image_service import (
    concept_has_on_disk_image,
    concept_image_served_to_apps,
    concept_image_write_confirmed,
    generate_concept_image_logic,
    get_concept_image_path,
    get_concept_ids_with_images,
    sync_local_concept_image_to_web_api,
)
from app.services.lemma_generation_usage import LemmaGenerationRunStats

logger = logging.getLogger(__name__)
GENERATION_ATTEMPTS = 3
GENERATION_RETRY_BACKOFF_SECONDS = 1.0
CANDIDATE_QUERY_ATTEMPTS = 3


class ImagePrefillMisconfiguredError(Exception):
    """Admin cron worker cannot reach the web assets volume without ASSETS_PUBLISH_BASE_URL."""


def _require_web_publish_on_railway(*, dry_run: bool) -> None:
    if dry_run or not is_railway_runtime():
        return
    if object_storage_enabled():
        return
    if (settings.assets_publish_base_url or "").strip():
        return
    raise ImagePrefillMisconfiguredError(
        "ASSETS_PUBLISH_BASE_URL is unset on this admin cron worker. "
        "The Flutter app saves concept images via POST to the web API (/concept-image/upload); "
        "admin batch prefill must publish there too. On the admin cron worker in Railway set "
        "ASSETS_PUBLISH_BASE_URL=https://archipelago-production.up.railway.app and "
        "API_CLIENT_SECRET to the same value as on the web service, then redeploy."
    )


def _is_gemini_quota_error(message: str) -> bool:
    lower = message.lower()
    return "quota exceeded" in lower or "exceeded your current quota" in lower


def _short_generation_error(message: str) -> str:
    """One-line summary for cron terminal output."""
    text = message.strip()
    for prefix in (
        "Failed to generate image: ",
        "Failed to generate image with Gemini: ",
        "Gemini API error: ",
    ):
        if text.startswith(prefix):
            text = text[len(prefix) :].strip()
    lower = text.lower()
    if _is_gemini_quota_error(text):
        return text.split("\n", 1)[0].strip()
    if "503" in lower or "unavailable" in lower or "fail to execute model" in lower:
        return "503 service unavailable"
    if "timeout" in lower:
        return "request timed out"
    first_line = text.split("\n", 1)[0].strip()
    if len(first_line) > 100:
        return first_line[:97] + "..."
    return first_line


def _print_image_prefill_summary(
    stats: dict[str, Any],
    cost_stats: LemmaGenerationRunStats,
    *,
    assets_root: Any = None,
    dry_run: bool = False,
) -> None:
    if cost_stats.interrupted:
        status = "interrupted"
    else:
        status = "complete"

    candidates = stats.get("candidates", 0)
    processed = stats.get("processed", 0)
    filled = stats.get("filled", 0)
    errors = stats.get("errors", 0)
    skipped = stats.get("skipped", 0)
    synced = stats.get("synced", 0)
    dry_run_lines = stats.get("dry_run_list_len", 0)

    lines = [
        "",
        "image_prefill — done",
        f"  status: {status}",
    ]
    if dry_run:
        lines.append(f"  listed {dry_run_lines} of {candidates} candidates")
    else:
        line = f"  generated {filled} · failed {errors} · processed {processed}/{candidates}"
        if synced:
            line += f" · synced {synced} (worker → web)"
        if skipped:
            line += f" · skipped {skipped} (already served)"
        lines.append(line)
    if assets_root is not None and not dry_run:
        lines.append(f"  assets: {assets_root}")
    if not dry_run:
        n_images = cost_stats.lemmas_generated
        cost = cost_stats.total_cost_usd
        if n_images:
            avg = cost / n_images
            lines.append(f"  cost: ${cost:.4f} ({n_images} images, ${avg:.4f}/image)")
        elif processed == 0 and status == "complete":
            lines.append("  cost: $0.0000 (no images generated)")
    print("\n".join(lines), flush=True)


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
        return "(DATABASE_URL not set)"
    if database_url.strip().lower().startswith("sqlite"):
        return f"sqlite ({database_url[:60]}{'…' if len(database_url) > 60 else ''})"
    try:
        normalized = database_url.replace("postgresql+asyncpg://", "postgresql://")
        p = urlparse(normalized)
        host = p.hostname or "?"
        name = (p.path or "").lstrip("/") or "?"
        return f"{host} / {name}"
    except Exception:
        return "(DATABASE_URL set)"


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
        if concept_has_on_disk_image(concept_id):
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
            on_priority_topics = concept_ids_on_topics(session, concept_ids, priority_topics)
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
    out_stats: dict[str, Any] | None = None,
    concept_ids_allowlist: set[int] | None = None,
    run_context: PrefillRunContext | None = None,
) -> dict[str, Any]:
    ctx = run_context or PrefillRunContext()
    candidates = _candidate_rows(
        session,
        topics_only=topics_only,
        priority_topics=priority_topics,
    )
    candidates = filter_by_concept_allowlist(
        candidates,
        concept_ids_allowlist,
        lambda row: row[0],
    )
    if not dry_run:
        candidates = [row for row in candidates if not concept_image_served_to_apps(row[0])]
    n_candidates = len(candidates)

    header_lines = ["image_prefill"]
    if is_railway_runtime():
        header_lines[0] += " (Railway)"
    if priority_topics is not None:
        header_lines[0] = f"image_prefill — {format_topics_overview(session, priority_topics)}"
    header_lines.append(f"  database: {_db_target_line(settings.database_url)}")
    if object_storage_enabled():
        header_lines.append("  media: Cloudflare R2")
    else:
        try:
            assets_root = ensure_concept_assets_directory()
            header_lines.append(f"  assets: {assets_root}")
        except OSError as exc:
            header_lines.append(f"  assets: (not writable: {exc})")
        publish_base = (settings.assets_publish_base_url or "").strip()
        if publish_base:
            header_lines.append(f"  publish-to-web: {publish_base}")
        elif is_railway_runtime():
            header_lines.append(
                "  ERROR: ASSETS_PUBLISH_BASE_URL unset — images would only land on this worker"
            )
    header_lines.append(f"  candidates: {n_candidates}")
    if priority_topics is not None:
        scope = "listed topics only" if topics_only is not None else "prioritize listed topics first"
        header_lines.append(f"  topics: {scope}")
    mode = "dry-run" if dry_run else "generate"
    limit = f"list {max_items}" if dry_run else f"max {max_items}"
    header_lines.append(f"  mode: {mode} · {limit}")
    print("\n".join(header_lines), flush=True)
    print(flush=True)
    _require_web_publish_on_railway(dry_run=dry_run)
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
        "skipped": 0,
        "synced": 0,
        "dry_run_list_len": 0,
    }
    if out_stats is not None:
        out_stats.clear()
        out_stats.update(stats)

    for concept_id, concept_term, eligible_users in candidates:
        if ctx.cancelled():
            stats["cancelled"] = True
            print("Cancelled by request.", flush=True)
            break
        if stats["filled"] >= max_items and not dry_run:
            break
        if dry_run and stats["dry_run_list_len"] >= max_items:
            break

        try:
            if not dry_run:
                if concept_image_served_to_apps(concept_id):
                    stats["skipped"] += 1
                    if out_stats is not None:
                        out_stats["skipped"] = stats["skipped"]
                    print(
                        f'"{concept_term}" ({concept_id}) users={eligible_users} · SKIP · already served',
                        flush=True,
                    )
                    continue
                if publish_base and concept_has_on_disk_image(concept_id):
                    try:
                        sync_local_concept_image_to_web_api(concept_id)
                        if concept_image_served_to_apps(concept_id):
                            stats["synced"] += 1
                            if out_stats is not None:
                                out_stats["synced"] = stats["synced"]
                            print(
                                f'"{concept_term}" ({concept_id}) users={eligible_users} · SYNC · worker → web',
                                flush=True,
                            )
                            continue
                    except Exception as exc:
                        logger.warning(
                            "image_prefill sync failed for concept_id=%s: %s",
                            concept_id,
                            exc,
                        )
                        print(
                            f'"{concept_term}" ({concept_id}) users={eligible_users} · '
                            f"sync failed ({_short_generation_error(str(exc))}), regenerating",
                            flush=True,
                        )

            stats["processed"] += 1
            if out_stats is not None:
                out_stats["processed"] = stats["processed"]

            if dry_run:
                stats["dry_run_list_len"] += 1
                if out_stats is not None:
                    out_stats["dry_run_list_len"] = stats["dry_run_list_len"]
                print(
                    f"[{stats['dry_run_list_len']}/{max_items}] "
                    f'"{concept_term}" ({concept_id}) users={eligible_users}',
                    flush=True,
                )
                continue

            session.rollback()
            request = GenerateImageRequest(concept_id=concept_id)
            generated = False
            last_error = "unknown error"
            use_r2 = object_storage_enabled()
            image_path = None if use_r2 else get_concept_image_path(concept_id)
            cancelled_mid_item = False
            for attempt in range(1, GENERATION_ATTEMPTS + 1):
                if ctx.cancelled():
                    stats["cancelled"] = True
                    print("Cancelled by request.", flush=True)
                    cancelled_mid_item = True
                    break
                token_usage: dict[str, Any] = {}
                try:
                    def _generate_once() -> None:
                        with Session(engine) as work_session:
                            generate_concept_image_logic(
                                work_session,
                                request,
                                captured_usage=token_usage,
                            )
                            work_session.commit()

                    _, was_cancelled = run_with_cancel_poll(ctx.should_cancel, _generate_once)
                    if was_cancelled:
                        stats["cancelled"] = True
                        print("Cancelled by request.", flush=True)
                        cancelled_mid_item = True
                        break
                    if not use_r2:
                        image_path = get_concept_image_path(concept_id)
                    if concept_image_write_confirmed(concept_id):
                        generated = True
                        if cost_stats is not None and token_usage:
                            cost_stats.add_imagen_usage(token_usage)
                        break
                    last_error = (
                        "image missing after generate"
                        if use_r2
                        else f"file missing at {image_path}"
                    )
                except Exception as e:
                    last_error = str(e)
                    if attempt < GENERATION_ATTEMPTS:
                        if sleep_with_cancel(
                            GENERATION_RETRY_BACKOFF_SECONDS * attempt,
                            ctx.should_cancel,
                        ):
                            stats["cancelled"] = True
                            print("Cancelled by request.", flush=True)
                            cancelled_mid_item = True
                            break

            if cancelled_mid_item:
                break

            if generated:
                stats["filled"] += 1
                if out_stats is not None:
                    out_stats["filled"] = stats["filled"]
                if cost_stats is not None:
                    cost_stats.lemmas_generated += 1
                print(
                    f"[{stats['filled']}/{max_items}] "
                    f'"{concept_term}" ({concept_id}) users={eligible_users} · OK',
                    flush=True,
                )
            else:
                stats["errors"] += 1
                if out_stats is not None:
                    out_stats["errors"] = stats["errors"]
                print(
                    f"[{stats['filled']}/{max_items}] "
                    f'"{concept_term}" ({concept_id}) users={eligible_users} · FAIL · '
                    f"{_short_generation_error(last_error)}",
                    flush=True,
                )
        except Exception as e:
            session.rollback()
            stats["errors"] += 1
            if out_stats is not None:
                out_stats["errors"] = stats["errors"]
            print(
                f"[{stats['filled']}/{max_items}] "
                f'"{concept_term}" ({concept_id}) users={eligible_users} · FAIL · '
                f"{_short_generation_error(str(e))}",
                flush=True,
            )
            logger.warning(
                "image_prefill failed concept_id=%s: %s",
                concept_id,
                e,
            )

    return stats


def run_prefill_job(
    *,
    max_items: int = 100,
    topics: list[str | int] | None = None,
    topics_only: bool = False,
    dry_run: bool = False,
    assets_path: str | None = None,
    concept_ids_allowlist: set[int] | None = None,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
) -> int:
    if topics is not None and len(topics) == 0:
        print("ERROR: topics list must be non-empty when provided", file=sys.stderr)
        return 1
    priority_topics_set: set[int] | None = None
    topics_only_set: set[int] | None = None
    if topics is not None:
        try:
            with Session(engine) as session:
                priority_topics_set = resolve_topic_filter(session, topics)
                if topics_only:
                    topics_only_set = priority_topics_set
        except ValueError as e:
            print(f"ERROR: {e}", file=sys.stderr)
            return 1

    if assets_path is not None:
        os.environ["ASSETS_PATH"] = assets_path.strip()
        reset_assets_directory_cache()
        from app.core import config as config_module

        config_module.settings.assets_path = assets_path.strip()

    logging.basicConfig(level=logging.WARNING, format="%(levelname)s %(message)s")
    # Silence verbose service logs; cron prints one line per concept.
    for noisy_logger in (
        "app.services.image_service",
        "app.api.v1.endpoints.concept_image",
    ):
        logging.getLogger(noisy_logger).setLevel(logging.CRITICAL)

    if not object_storage_enabled():
        try:
            ensure_concept_assets_directory()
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
    stats: dict[str, Any] = {
        "candidates": 0,
        "processed": 0,
        "filled": 0,
        "errors": 0,
        "skipped": 0,
        "synced": 0,
        "dry_run_list_len": 0,
    }
    run_context = PrefillRunContext(should_cancel=should_cancel, log_line=log_line)
    exit_code = 0
    try:
        with Session(engine) as session:
            run(
                session,
                max_items=max_items,
                topics_only=topics_only_set,
                priority_topics=priority_topics_set,
                dry_run=dry_run,
                cost_stats=cost_stats if not dry_run else None,
                out_stats=stats,
                concept_ids_allowlist=concept_ids_allowlist,
                run_context=run_context,
            )
        logger.info(
            "image_prefill done: candidates=%s processed=%s filled=%s skipped=%s errors=%s dry_run_lines=%s",
            stats.get("candidates", 0),
            stats.get("processed", 0),
            stats.get("filled", 0),
            stats.get("skipped", 0),
            stats.get("errors", 0),
            stats.get("dry_run_list_len", 0),
        )
    except KeyboardInterrupt:
        cost_stats.interrupted = True
        logger.warning("Interrupted by user (KeyboardInterrupt)")
        exit_code = 130
    except ImagePrefillMisconfiguredError as e:
        print(f"ERROR: {e}", file=sys.stderr, flush=True)
        logger.error("image_prefill misconfigured: %s", e)
        exit_code = 1
    except Exception:
        logger.exception("image_prefill job failed")
        exit_code = 1
    finally:
        _print_image_prefill_summary(
            stats,
            cost_stats,
            assets_root=assets_root,
            dry_run=dry_run,
        )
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
        help="Prioritize concepts on these topics (numeric id, exact name, or regex); "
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
