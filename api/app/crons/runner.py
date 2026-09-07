"""
Single entrypoint for all scheduled jobs.

  python -m app.crons.runner
    Run every enabled job whose cron schedule falls in this platform tick (UTC).

  python -m app.crons.runner --job notifications
    Run one job once (ignores schedule); useful for debugging.

Platform note: Railway `cronSchedule` must invoke this runner at least as often as the
finest granularity required by jobs in crons.yaml (currently */15). YAML schedules are
UTC. Matching uses a catch-up window equal to that tick so a late container start still
runs the jobs that belonged to this tick, once.
"""
from __future__ import annotations

import argparse
import logging
import time
from datetime import datetime, timedelta, timezone
from typing import Any, Callable

from croniter import croniter

from app.crons.config import CronJobDef, load_cron_config
from app.services.admin_cron_run_service.scheduled import (
    prune_older_than,
    record_job_finish,
    record_job_start,
    take_run_summary,
)
from app.crons.jobs import (
    grammar_article_quiz,
    grammar_articles,
    grammar_breakdown_prefill,
    grammar_catalog,
    grammar_import,
    grammar_tag_lemmas,
    image_prefill,
    lemma_prefill,
    notifications,
    trophies,
)
from app.core.firebase_bootstrap import configure_firebase_credentials_from_env

logger = logging.getLogger(__name__)

# Must match `cronSchedule` in api/railway.cron.toml. Railway starts this process on
# that cadence, but the container is often ready 1+ minutes late. Exact-minute matching
# then skips daily jobs such as trophies (`15 0 * * *`).
PLATFORM_TICK = timedelta(minutes=15)


def _as_naive_utc(now: datetime) -> datetime:
    if now.tzinfo is not None:
        return now.astimezone(timezone.utc).replace(tzinfo=None)
    return now


def cron_matches_now(
    schedule: str,
    now: datetime,
    *,
    window: timedelta = PLATFORM_TICK,
) -> bool:
    """True if `schedule` should fire in the platform tick ending at `now`.

    A job matches when its next fire after `now - window` is at or before `now`.
    That catches a late */15 start (00:16 still runs `15 0 * * *`) without
    running the same daily job again at 00:30.
    """
    n = _as_naive_utc(now)
    start = n - window
    nxt = croniter(schedule, start).get_next(datetime)
    return start < nxt <= n


def _coerce_params(params: dict[str, Any]) -> dict[str, Any]:
    """Normalize YAML nulls and optional list fields."""
    out = dict(params)
    for key in ("languages", "pairs"):
        if out.get(key) is None and key in out:
            out[key] = None
    return out


def _optional_str_list(value: Any) -> list[str] | None:
    if isinstance(value, list):
        return [str(x) for x in value]
    return None


def _optional_str(value: Any) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    return text or None


def _run_notifications(_params: dict[str, Any]) -> int:
    notifications.run_all()
    return 0


def _run_trophies(_params: dict[str, Any]) -> int:
    trophies.run_scheduled()
    return 0


def _run_grammar_catalog(params: dict[str, Any]) -> int:
    p = _coerce_params(params)
    count = p.get("count", 100)
    model = p.get("model_name") or p.get("model")
    mp = p.get("max_pairs")
    return grammar_catalog.run_catalog_job(
        pairs=_optional_str_list(p.get("pairs")),
        native=_optional_str(p.get("native")),
        learning=_optional_str(p.get("learning")),
        overwrite=bool(p.get("overwrite", False)),
        dry_run=bool(p.get("dry_run", False)),
        count=int(count) if count is not None else 100,
        model_name=str(model) if model else None,
        max_pairs=int(mp) if mp is not None else None,
    )


def _run_grammar_import(params: dict[str, Any]) -> int:
    p = _coerce_params(params)
    return grammar_import.run_import_job(
        overwrite=bool(p.get("overwrite", False)),
        pairs=_optional_str_list(p.get("pairs")),
        native=_optional_str(p.get("native")),
        learning=_optional_str(p.get("learning")),
    )


def _run_grammar_tag_lemmas(params: dict[str, Any]) -> int:
    p = _coerce_params(params)
    model = p.get("model_name") or p.get("model")
    return grammar_tag_lemmas.run_tag_job(
        overwrite=bool(p.get("overwrite", False)),
        pairs=_optional_str_list(p.get("pairs")),
        native=_optional_str(p.get("native")),
        learning=_optional_str(p.get("learning")),
        model_name=str(model) if model else None,
    )


def _run_grammar_article_quiz(params: dict[str, Any]) -> int:
    p = _coerce_params(params)
    mf = p.get("max_features")
    mp = p.get("max_pairs")
    model = p.get("model_name") or p.get("model")
    return grammar_article_quiz.run_quiz_job(
        overwrite=bool(p.get("overwrite", False)),
        pairs=_optional_str_list(p.get("pairs")),
        native=_optional_str(p.get("native")),
        learning=_optional_str(p.get("learning")),
        model_name=str(model) if model else None,
        max_features=int(mf) if mf is not None else None,
        max_pairs=int(mp) if mp is not None else None,
    )


def _run_grammar_articles(params: dict[str, Any]) -> int:
    p = _coerce_params(params)
    mf = p.get("max_features")
    mp = p.get("max_pairs")
    model = p.get("model_name") or p.get("model")
    return grammar_articles.run_articles_job(
        overwrite=bool(p.get("overwrite", False)),
        pairs=_optional_str_list(p.get("pairs")),
        native=_optional_str(p.get("native")),
        learning=_optional_str(p.get("learning")),
        model_name=str(model) if model else None,
        max_features=int(mf) if mf is not None else None,
        max_pairs=int(mp) if mp is not None else None,
    )


def _run_grammar_breakdown_prefill(params: dict[str, Any]) -> int:
    p = _coerce_params(params)
    langs = p.get("languages")
    if isinstance(langs, list):
        langs = [str(x) for x in langs]
    mi = p.get("max_items", 100)
    topics = p.get("topics")
    return grammar_breakdown_prefill.run_prefill_job(
        max_items=int(mi) if mi is not None else 100,
        languages=langs,
        topics=topics,
        topics_only=bool(p.get("topics_only", False)),
        dry_run=bool(p.get("dry_run", False)),
    )


def _run_image_prefill(params: dict[str, Any]) -> int:
    p = _coerce_params(params)
    topics = p.get("topics")
    mi = p.get("max_items", 100)
    return image_prefill.run_prefill_job(
        max_items=int(mi) if mi is not None else 100,
        topics=topics,
        topics_only=bool(p.get("topics_only", False)),
        dry_run=bool(p.get("dry_run", False)),
    )


def _run_lemma_prefill(params: dict[str, Any]) -> int:
    p = _coerce_params(params)
    langs = p.get("languages")
    if isinstance(langs, list):
        langs = [str(x) for x in langs]
    topics = p.get("topics")
    if isinstance(topics, str):
        topics = [topics]
    elif isinstance(topics, list):
        topics = [str(x) for x in topics]
    mi = p.get("max_items", 100)
    return lemma_prefill.run_prefill_job(
        max_items=int(mi) if mi is not None else 100,
        languages=langs,
        topics=topics,
        dry_run=bool(p.get("dry_run", False)),
    )


_JOB_HANDLERS: dict[str, Callable[[dict[str, Any]], int]] = {
    "notifications": _run_notifications,
    "trophies": _run_trophies,
    "image_prefill": _run_image_prefill,
    "lemma_prefill": _run_lemma_prefill,
    "grammar_breakdown_prefill": _run_grammar_breakdown_prefill,
    "grammar_import": _run_grammar_import,
    "grammar_catalog": _run_grammar_catalog,
    "grammar_articles": _run_grammar_articles,
    "grammar_article_quiz": _run_grammar_article_quiz,
    "grammar_tag_lemmas": _run_grammar_tag_lemmas,
}


def _safe_record(action: Callable[[], None], *, job_id: str, phase: str) -> None:
    try:
        action()
    except Exception:
        logger.warning("Could not record cron %s for %s", phase, job_id, exc_info=True)


def run_single_job(job: CronJobDef) -> int:
    handler = _JOB_HANDLERS.get(job.id)
    started = time.monotonic()
    started_at = datetime.now(timezone.utc)
    logger.info("Running cron job %s", job.id)
    take_run_summary()
    _safe_record(lambda: record_job_start(job.id, started_at), job_id=job.id, phase="start")
    exit_code = 1
    try:
        if handler is None:
            logger.error("Unknown cron job id: %s", job.id)
            return 1
        exit_code = int(handler(job.params or {}))
        return exit_code
    except Exception:
        logger.exception("cron job %s failed", job.id)
        exit_code = 1
        return 1
    finally:
        duration_s = time.monotonic() - started
        logger.info("cron job %s duration_s=%.3f", job.id, duration_s)
        finished_at = datetime.now(timezone.utc)
        code = exit_code
        summary = take_run_summary()
        _safe_record(
            lambda: record_job_finish(
                job.id,
                finished_at=finished_at,
                exit_code=code,
                duration_s=duration_s,
                summary=summary,
            ),
            job_id=job.id,
            phase="finish",
        )


def run_scheduled_pass(now: datetime | None = None) -> int:
    """Run all enabled jobs whose schedule matches `now` (default: UTC now)."""
    if now is None:
        now = datetime.now(timezone.utc)
    cfg = load_cron_config()
    exit_code = 0
    started = time.monotonic()
    ran = 0
    for job in cfg.jobs:
        if not job.enabled:
            logger.debug("Skip disabled job %s", job.id)
            continue
        if not cron_matches_now(job.schedule, now):
            logger.debug("Skip job %s (schedule %s does not match %s)", job.id, job.schedule, now.isoformat())
            continue
        ran += 1
        code = run_single_job(job)
        if code != 0:
            exit_code = code
    try:
        prune_older_than(now=now)
    except Exception:
        logger.warning("Could not prune scheduled cron history", exc_info=True)
    logger.info(
        "cron scheduled pass jobs_run=%s duration_s=%.3f",
        ran,
        time.monotonic() - started,
    )
    return exit_code


def main(argv: list[str] | None = None) -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    # Ensure Firebase Admin credentials are available in cron process too.
    configure_firebase_credentials_from_env()
    parser = argparse.ArgumentParser(description="Run scheduled jobs from app/crons/crons.yaml")
    parser.add_argument(
        "--job",
        metavar="ID",
        help="Run a single job by id (ignores schedule). E.g. notifications, trophies, image_prefill, lemma_prefill, grammar_breakdown_prefill, grammar_import, grammar_catalog, grammar_articles, grammar_article_quiz, grammar_tag_lemmas.",
    )
    args = parser.parse_args(argv)

    if args.job:
        cfg = load_cron_config()
        job = next((j for j in cfg.jobs if j.id == args.job), None)
        if job is None:
            logger.error("No job with id %r in cron config", args.job)
            return 1
        return run_single_job(job)

    return run_scheduled_pass()


if __name__ == "__main__":
    raise SystemExit(main())
