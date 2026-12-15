"""
Prefill the current image model's concept images to Cloudflare R2; images keep a version per
model (image_service/versions.py), so this also reruns concepts with a new model.

The work list is the Cards tab's image generate button's under the job's params
(``prefill_scope``): concepts with a term and no version of the current image model, ordered by
``admin_cards.priority`` (public topics, then A1.1 before A1.2, then missing before older). A
learner's card that has any image is left alone: an upload (possibly their own photo) is stored
as a model's version, so a rerun would replace it. Generation is the app's
(``generate_concept_image_logic``, topic context from all linked topics); WebP bytes go to R2
and the version is recorded.

Run from the api/ directory (needs DATABASE_URL + R2 keys in api/.env):
  python -m app.crons.jobs.image_prefill
  python -m app.crons.jobs.image_prefill --topics 12 "A1 Vocab"
  python -m app.crons.runner --job image_prefill

The admin's Cards tab hands its own work list (``items``: the first ``max_items`` of the same
list under its filters), optionally with ``rerun``: the current model's image is made again and
replaces the stored one.
"""

from __future__ import annotations

import argparse
import logging
import sys
import time
from collections import Counter
from typing import Any, Callable

from sqlalchemy import select
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import db_target_line
from app.crons.prefill_controls import (
    PrefillRunContext,
    run_with_cancel_poll,
    sleep_with_cancel,
)
from app.crons.prefill_scope import scheduled_items
from app.crons.summary import made_summary, set_run_summary
from app.crons.topic_filter import topic_level_key
from app.models.concept_topic import ConceptTopic
from app.models.topic import Topic
from app.schemas.concept import GenerateImageRequest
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


def _topic_name(session: Session, concept_id: int) -> str:
    """The concept's lowest topic (A1.1 Vocab before A1.2 Vocab), for the run's note."""
    names = session.exec(
        select(Topic.name).join(ConceptTopic, ConceptTopic.topic_id == Topic.id)
        .where(ConceptTopic.concept_id == concept_id)
    ).scalars().all()
    session.rollback()
    return min(names, key=topic_level_key) if names else "no topic"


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
    if not dry_run:
        set_run_summary(
            f"made {filled} images · failed {errors}" + (f" · skipped {skipped}" if skipped else ""),
            made_summary(stats.get("made") or {}),
        )


def run(
    session: Session,
    *,
    max_items: int,
    items: list[tuple[int, str]],
    dry_run: bool = False,
    cost_stats: LemmaGenerationRunStats | None = None,
    out_stats: dict[str, Any] | None = None,
    run_context: PrefillRunContext | None = None,
    rerun: bool = False,
    label: str = "admin list",
) -> dict[str, Any]:
    ctx = run_context or PrefillRunContext()
    candidates = [(int(cid), str(term)) for cid, term in items]
    n_candidates = len(candidates)

    header_lines = ["image_prefill"]
    if is_railway_runtime():
        header_lines[0] += " (Railway)"
    header_lines.append(f"  database: {db_target_line(settings.database_url)}")
    header_lines.append("  media: Cloudflare R2")
    header_lines.append(
        f"  candidates: {n_candidates} ({label}"
        + (", rerun: replaces the current model's image)" if rerun else ")")
    )
    mode = "dry-run" if dry_run else "generate"
    limit = f"list {max_items}" if dry_run else f"max {max_items}"
    header_lines.append(f"  mode: {mode} · {limit}")
    ctx.print("\n".join(header_lines))
    ctx.print("")
    _require_r2(dry_run=dry_run)
    logger.info(
        "image_prefill starting: candidates=%s max_items=%s dry_run=%s",
        n_candidates,
        max_items,
        dry_run,
    )

    # The caller's out_stats (when given) is the live counter dict it reads while the run goes.
    stats: dict[str, Any] = out_stats if out_stats is not None else {}
    stats.clear()
    stats.update({
        "candidates": n_candidates,
        "processed": 0,
        "filled": 0,
        "errors": 0,
        "skipped": 0,
        "dry_run_list_len": 0,
        "made": Counter(),  # (topic, "image") -> images made, for the run's note in Ops
    })

    for concept_id, concept_term in candidates:
        if ctx.cancelled():
            stats["cancelled"] = True
            ctx.print("Cancelled by request.")
            break
        if stats["filled"] >= max_items and not dry_run:
            break
        if dry_run and stats["dry_run_list_len"] >= max_items:
            break

        item_label = f'"{concept_term}" ({concept_id})'
        try:
            if not dry_run and not rerun:
                if concept_image_served_to_apps(concept_id):
                    stats["skipped"] += 1
                    ctx.print(f"{item_label} · SKIP · already served")
                    continue

            stats["processed"] += 1

            if dry_run:
                stats["dry_run_list_len"] += 1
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
            ctx.item_done(generated)
            if generated:
                stats["filled"] += 1
                stats["made"][(_topic_name(session, concept_id), "image")] += 1
                if cost_stats is not None:
                    cost_stats.lemmas_generated += 1
                ctx.print(
                    f"[{stats['filled']}/{max_items}] {item_label} · OK · {elapsed:.1f}s"
                )
            else:
                stats["errors"] += 1
                ctx.print(
                    f"[{stats['filled']}/{max_items}] {item_label} · FAIL · "
                    f"{_short_generation_error(last_error)} · {elapsed:.1f}s"
                )
                if config_error:
                    ctx.print("Stopping: this error will fail every remaining concept.")
                    break
        except Exception as e:
            session.rollback()
            ctx.item_done(False)
            stats["errors"] += 1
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
    dry_run: bool = False,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
    on_item: Callable[[bool], None] | None = None,
    items: list[tuple[int, str]] | None = None,
    rerun: bool = False,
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
    label = "admin list"
    if items is None:
        label = "scheduled"
        print("image_prefill: listing concepts without the current model's image…", flush=True)
        try:
            items = scheduled_items("image", topics=topics)
        except ValueError as e:
            print(f"ERROR: {e}", file=sys.stderr)
            return 1
        except Exception:
            logger.exception("image_prefill could not list its work")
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
    run_context = PrefillRunContext(should_cancel=should_cancel, log_line=log_line, on_item=on_item)
    exit_code = 0
    try:
        with Session(engine) as session:
            run(
                session,
                max_items=max_items,
                items=items,
                dry_run=dry_run,
                cost_stats=cost_stats if not dry_run else None,
                out_stats=stats,
                run_context=run_context,
                rerun=rerun,
                label=label,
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
        help="Only concepts on these topics (numeric id, exact name, or regex)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="List prioritized work without generating images",
    )
    args = parser.parse_args()

    return run_prefill_job(
        max_items=max(1, args.max_items),
        topics=args.topics,
        dry_run=args.dry_run,
    )


if __name__ == "__main__":
    raise SystemExit(main())
