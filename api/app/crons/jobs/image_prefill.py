"""
Prefill the current image model's concept images to Cloudflare R2; images keep a version per
model (image_service/versions.py), so this also reruns concepts with a new model.

Candidates: concepts with a term, no version of the current image model, and at least one
user who sees them in the dictionary. A learner's card that has any image is left alone: an
upload (possibly their own photo) is stored as a model's version, so a rerun would replace it. Generation is the app's (``generate_concept_image_logic``,
topic context from all linked topics); WebP bytes go to R2 and the version is recorded.

Priority:
1) concepts on --topics first (when provided; use --topics-only to restrict to those topics only)
2) direct dictionary users (desc)
3) matching topic name alphabetical (desc)
4) concept_id (asc)

Run from the api/ directory (needs DATABASE_URL + R2 keys in api/.env):
  python -m app.crons.jobs.image_prefill
  python -m app.crons.jobs.image_prefill --topics 12 "A1 Vocab"
  python -m app.crons.jobs.image_prefill --topics "A1 Vocab.*" --topics-only
  python -m app.crons.runner --job image_prefill
"""

from __future__ import annotations

import argparse
import logging
import sys
import time
from typing import Any, Callable
from urllib.parse import urlparse

from sqlalchemy import exists, func, select
from sqlalchemy.orm import aliased
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import exec_rows_with_retry
from app.crons.prefill_controls import (
    PrefillRunContext,
    filter_by_concept_allowlist,
    run_with_cancel_poll,
    sleep_with_cancel,
)
from app.crons.topic_filter import (
    concept_ids_on_topics,
    format_topics_overview,
    resolve_topic_filter,
)
from app.models.concept import Concept
from app.models.concept_image import ConceptImage
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.topic import Topic
from app.models.user import User
from app.schemas.concept import GenerateImageRequest
from app.services.ai_model_service import current_model
from app.services.filter_service.queries import concept_dictionary_visible_for_user
from app.services.image_service.service import (
    concept_image_served_to_apps,
    concept_image_write_confirmed,
    generate_concept_image_logic,
)
from app.services.lemma_service.generation_usage import LemmaGenerationRunStats
from app.services.object_storage import boto3_importable, object_storage_enabled
from app.utils.railway_remote import is_railway_runtime

logger = logging.getLogger(__name__)
GENERATION_ATTEMPTS = 3
GENERATION_RETRY_BACKOFF_SECONDS = 1.0
CANDIDATE_QUERY_ATTEMPTS = 3


def _exec_rows_with_retry(session: Session, stmt: Any, *, label: str) -> list[Any]:
    """Shared retry helper bound to this job's name and attempt budget."""
    return exec_rows_with_retry(
        session,
        stmt,
        label=label,
        job_name="image_prefill",
        max_attempts=CANDIDATE_QUERY_ATTEMPTS,
    )


class ImagePrefillMisconfiguredError(Exception):
    """Prefill cannot run without Cloudflare R2 credentials."""


def _require_r2(*, dry_run: bool) -> None:
    if dry_run:
        return
    if not object_storage_enabled():
        raise ImagePrefillMisconfiguredError(
            "image_prefill requires Cloudflare R2 "
            "(MEDIA_BUCKET, MEDIA_ACCESS_KEY_ID, MEDIA_SECRET_ACCESS_KEY). "
            "There is no local volume or ASSETS_PATH fallback."
        )
    if not boto3_importable():
        raise ImagePrefillMisconfiguredError(
            "image_prefill needs boto3 to write to R2. "
            "`railway run` uses your local Python — install API deps: "
            "pip install -r requirements.txt"
        )


def _is_config_error(exc: BaseException) -> bool:
    """Errors that will fail every concept; do not retry or continue the batch."""
    if isinstance(exc, (ImportError, ModuleNotFoundError)):
        return True
    text = str(exc).lower()
    return "no module named 'boto3'" in text or "no module named \"boto3\"" in text


def _is_quota_error(message: str) -> bool:
    lower = message.lower()
    return "quota exceeded" in lower or "exceeded your current quota" in lower


def _short_generation_error(message: str) -> str:
    """One-line summary for cron terminal output."""
    text = message.strip()
    for prefix in (
        "Failed to generate image: ",
    ):
        if text.startswith(prefix):
            text = text[len(prefix) :].strip()
    lower = text.lower()
    if _is_quota_error(text):
        return text.split("\n", 1)[0].strip()
    if "503" in lower or "unavailable" in lower:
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
        if skipped:
            line += f" · skipped {skipped} (already served)"
        lines.append(line)
    if not dry_run:
        n_images = cost_stats.lemmas_generated
        cost = cost_stats.total_cost_usd
        if n_images:
            avg = cost / n_images
            lines.append(f"  cost: ${cost:.4f} ({n_images} images, ${avg:.4f}/image)")
        elif processed == 0 and status == "complete":
            lines.append("  cost: $0.0000 (no images generated)")
    print("\n".join(lines), flush=True)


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
    log: Callable[[str], None] | None = None,
) -> list[tuple[int, str, int]]:
    """
    Returns sorted rows: (concept_id, term, direct_users).
    """
    def _log(message: str) -> None:
        if log is not None:
            log(message)

    image_model = current_model("image")
    _log(f"querying dictionary-visible concepts without a {image_model} image (can take a minute)…")
    allowed_concepts = None
    if topics_only is not None:
        allowed_concepts = (
            select(ConceptTopic.concept_id)
            .where(ConceptTopic.topic_id.in_(list(topics_only)))
            .distinct()
        )

    learner = aliased(User)
    learner_ids = select(learner.id).where(learner.is_admin == False)  # noqa: E712
    direct_stmt = (
        select(
            Concept.id.label("concept_id"),
            Concept.term.label("term"),
            func.count(func.distinct(User.id)).label("direct_users"),
        )
        .select_from(User)
        .join(Concept, concept_dictionary_visible_for_user(User.id))
        .where(func.trim(Concept.term) != "")
        .where(~exists().where(ConceptImage.concept_id == Concept.id, ConceptImage.model == image_model))
        # A learner's card with any image keeps it: it may be their own photo (uploads are stored
        # as a model's version), and the new model's version would be shown in its place.
        .where(~(exists().where(ConceptImage.concept_id == Concept.id) & Concept.user_id.in_(learner_ids)))
        .group_by(Concept.id, Concept.term)
    )
    if allowed_concepts is not None:
        direct_stmt = direct_stmt.where(Concept.id.in_(allowed_concepts))

    queried_at = time.monotonic()
    direct_counts: dict[int, tuple[str, int]] = {}
    for concept_id_raw, term_raw, count_raw in _exec_rows_with_retry(
        session,
        direct_stmt,
        label="direct candidate aggregation",
    ):
        if concept_id_raw is None:
            continue
        concept_id = int(concept_id_raw)
        term = (term_raw or "").strip() or "(empty concept term)"
        direct_counts[concept_id] = (term, int(count_raw or 0))

    out: list[tuple[int, str, int]] = [
        (concept_id, term, users) for concept_id, (term, users) in direct_counts.items() if users > 0
    ]
    _log(
        f"  {len(out)} candidates without images "
        f"({time.monotonic() - queried_at:.1f}s)"
    )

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
    ctx.print("Loading candidates…")
    candidates = _candidate_rows(
        session,
        topics_only=topics_only,
        priority_topics=priority_topics,
        log=ctx.print,
    )
    candidates = filter_by_concept_allowlist(
        candidates,
        concept_ids_allowlist,
        lambda row: row[0],
    )
    n_candidates = len(candidates)

    header_lines = ["image_prefill"]
    if is_railway_runtime():
        header_lines[0] += " (Railway)"
    if priority_topics is not None:
        header_lines[0] = f"image_prefill — {format_topics_overview(session, priority_topics)}"
    header_lines.append(f"  database: {_db_target_line(settings.database_url)}")
    header_lines.append("  media: Cloudflare R2")
    header_lines.append(f"  candidates: {n_candidates}")
    if priority_topics is not None:
        scope = "listed topics only" if topics_only is not None else "prioritize listed topics first"
        header_lines.append(f"  topics: {scope}")
    mode = "dry-run" if dry_run else "generate"
    limit = f"list {max_items}" if dry_run else f"max {max_items}"
    header_lines.append(f"  mode: {mode} · {limit}")
    ctx.print("\n".join(header_lines))
    ctx.print("")
    _require_r2(dry_run=dry_run)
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
        "dry_run_list_len": 0,
    }
    if out_stats is not None:
        out_stats.clear()
        out_stats.update(stats)

    for concept_id, concept_term, eligible_users in candidates:
        if ctx.cancelled():
            stats["cancelled"] = True
            ctx.print("Cancelled by request.")
            break
        if stats["filled"] >= max_items and not dry_run:
            break
        if dry_run and stats["dry_run_list_len"] >= max_items:
            break

        item_label = f'"{concept_term}" ({concept_id}) users={eligible_users}'
        try:
            if not dry_run:
                if concept_image_served_to_apps(concept_id):
                    stats["skipped"] += 1
                    if out_stats is not None:
                        out_stats["skipped"] = stats["skipped"]
                    ctx.print(f"{item_label} · SKIP · already served")
                    continue

            stats["processed"] += 1
            if out_stats is not None:
                out_stats["processed"] = stats["processed"]

            if dry_run:
                stats["dry_run_list_len"] += 1
                if out_stats is not None:
                    out_stats["dry_run_list_len"] = stats["dry_run_list_len"]
                ctx.print(
                    f"[{stats['dry_run_list_len']}/{max_items}] {item_label}"
                )
                continue

            slot = stats["filled"] + stats["errors"] + 1
            ctx.print(f"[{slot}/{max_items}] {item_label} · generating")
            session.rollback()
            request = GenerateImageRequest(concept_id=concept_id)
            generated = False
            last_error = "unknown error"
            cancelled_mid_item = False
            config_error = False
            generated_at = time.monotonic()
            for attempt in range(1, GENERATION_ATTEMPTS + 1):
                if ctx.cancelled():
                    stats["cancelled"] = True
                    ctx.print("Cancelled by request.")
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
                        ctx.print("Cancelled by request.")
                        cancelled_mid_item = True
                        break
                    if concept_image_write_confirmed(concept_id):
                        generated = True
                        if cost_stats is not None and token_usage:
                            cost_stats.add_usage(token_usage)
                        break
                    last_error = "image missing after generate (R2 / concept_image)"
                except Exception as e:
                    last_error = str(e)
                    if _is_config_error(e):
                        config_error = True
                        break
                    if attempt < GENERATION_ATTEMPTS:
                        ctx.print(
                            f"[{slot}/{max_items}] {item_label} · retry {attempt + 1}/"
                            f"{GENERATION_ATTEMPTS} · {_short_generation_error(last_error)}"
                        )
                        if sleep_with_cancel(
                            GENERATION_RETRY_BACKOFF_SECONDS * attempt,
                            ctx.should_cancel,
                        ):
                            stats["cancelled"] = True
                            ctx.print("Cancelled by request.")
                            cancelled_mid_item = True
                            break

            if cancelled_mid_item:
                break

            elapsed = time.monotonic() - generated_at
            if generated:
                stats["filled"] += 1
                if out_stats is not None:
                    out_stats["filled"] = stats["filled"]
                if cost_stats is not None:
                    cost_stats.lemmas_generated += 1
                ctx.print(
                    f"[{stats['filled']}/{max_items}] {item_label} · OK · {elapsed:.1f}s"
                )
            else:
                stats["errors"] += 1
                if out_stats is not None:
                    out_stats["errors"] = stats["errors"]
                ctx.print(
                    f"[{stats['filled']}/{max_items}] {item_label} · FAIL · "
                    f"{_short_generation_error(last_error)} · {elapsed:.1f}s"
                )
                if config_error:
                    ctx.print("Stopping: this error will fail every remaining concept.")
                    break
        except Exception as e:
            session.rollback()
            stats["errors"] += 1
            if out_stats is not None:
                out_stats["errors"] = stats["errors"]
            ctx.print(
                f"[{stats['filled']}/{max_items}] {item_label} · FAIL · "
                f"{_short_generation_error(str(e))}"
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
    concept_ids_allowlist: set[int] | None = None,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
) -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    # Silence verbose service logs; cron prints one line per concept.
    for noisy_logger in (
        "app.services.image_service.service",
        "app.api.v1.endpoints.concept_image",
    ):
        logging.getLogger(noisy_logger).setLevel(logging.CRITICAL)

    print("image_prefill: starting", flush=True)
    if not dry_run:
        try:
            _require_r2(dry_run=False)
        except ImagePrefillMisconfiguredError as e:
            print(f"ERROR: {e}", file=sys.stderr)
            return 1
        print("image_prefill: writing to Cloudflare R2", flush=True)
    if topics is not None and len(topics) == 0:
        print("ERROR: topics list must be non-empty when provided", file=sys.stderr)
        return 1
    priority_topics_set: set[int] | None = None
    topics_only_set: set[int] | None = None
    if topics is not None:
        print(f"image_prefill: resolving topics {topics!r}", flush=True)
        try:
            with Session(engine) as session:
                priority_topics_set = resolve_topic_filter(session, topics)
                if topics_only:
                    topics_only_set = priority_topics_set
        except ValueError as e:
            print(f"ERROR: {e}", file=sys.stderr)
            return 1

    cost_stats = LemmaGenerationRunStats()
    stats: dict[str, Any] = {
        "candidates": 0,
        "processed": 0,
        "filled": 0,
        "errors": 0,
        "skipped": 0,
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
            dry_run=dry_run,
        )
    return exit_code


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Prefill missing concept images to Cloudflare R2",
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
    args = parser.parse_args()
    if args.topics_only and args.topics is None:
        print("ERROR: --topics-only requires --topics", file=sys.stderr)
        return 1

    return run_prefill_job(
        max_items=max(1, args.max_items),
        topics=args.topics,
        topics_only=args.topics_only,
        dry_run=args.dry_run,
    )


if __name__ == "__main__":
    raise SystemExit(main())
