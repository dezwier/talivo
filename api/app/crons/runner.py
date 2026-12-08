"""
Single entrypoint for all scheduled jobs, on the shared lfd-jobs scheduler
(learnfromdata shared/jobs/SPEC.md).

  python -m app.crons.runner
    Run every enabled job that is due (UTC): its latest scheduled time is after its last
    start and less than a day ago. A late container start, a missed tick or a daily
    platform tick never skips or doubles a run; the tick only decides how soon a job runs.

  python -m app.crons.runner --job notifications
    Run one job now (ignores schedule); useful for debugging.

  python -m app.crons.runner --list
    Show every job, its schedule and whether it is due.

Runs are recorded in `scheduled_cron_run` (the admin Cron history), which also tells the
scheduler when each job last started. A Postgres lock keeps two runners from overlapping.
"""
from __future__ import annotations

import argparse
import logging
from datetime import datetime, timezone
from typing import Any, Callable

from lfd_jobs import Scheduler
from lfd_jobs.runlog import advisory_lock

from app.crons.config import load_cron_config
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
from app.services.admin_cron_run_service.scheduled import (
    last_started,
    prune_older_than,
    record_job_finish,
    record_job_start,
    take_run_summary,
)

logger = logging.getLogger(__name__)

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


def _run_analytics_prune(params: dict[str, Any]) -> int:
    from app.core.analytics import analytics

    removed = analytics.prune(keep_days=int(params.get("keep_days", 400)))
    logging.getLogger(__name__).info("analytics_prune: %s events removed", removed)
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
    "analytics_prune": _run_analytics_prune,
    "image_prefill": _run_image_prefill,
    "lemma_prefill": _run_lemma_prefill,
    "grammar_breakdown_prefill": _run_grammar_breakdown_prefill,
    "grammar_import": _run_grammar_import,
    "grammar_catalog": _run_grammar_catalog,
    "grammar_articles": _run_grammar_articles,
    "grammar_article_quiz": _run_grammar_article_quiz,
    "grammar_tag_lemmas": _run_grammar_tag_lemmas,
}


class AdminRunLog:
    """lfd-jobs RunLog on Talivo's scheduled_cron_run table (the admin Cron history)."""

    def last_started(self, job_id: str) -> datetime | None:
        return last_started(job_id)

    def start(self, job_id: str, at: datetime) -> str:
        record_job_start(job_id, at)
        return job_id

    def finish(self, job_id: str, *, at: datetime, exit_code: int, duration_s: float, summary: str | None) -> None:
        record_job_finish(job_id, finished_at=at, exit_code=exit_code, duration_s=duration_s, summary=summary)


def build_scheduler() -> Scheduler:
    from app.core.database import engine

    return Scheduler(
        lambda: load_cron_config().jobs,
        _JOB_HANDLERS,
        AdminRunLog(),
        summary=take_run_summary,
        lock=lambda: advisory_lock(engine, "talivo-cron"),
    )


def run_scheduled_pass(now: datetime | None = None) -> int:
    """Run every enabled job that is due at `now` (default: UTC now), then prune history."""
    now = now or datetime.now(timezone.utc)
    exit_code = build_scheduler().run_due(now)
    try:
        prune_older_than(now=now)
    except Exception:
        logger.warning("Could not prune scheduled cron history", exc_info=True)
    return exit_code


def main(argv: list[str] | None = None) -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    parser = argparse.ArgumentParser(description="Run scheduled jobs from app/crons/crons.yaml")
    parser.add_argument("--job", metavar="ID", help=f"Run one job now (ignores schedule): {', '.join(_JOB_HANDLERS)}.")
    parser.add_argument("--list", action="store_true", help="Show every job, its schedule and whether it is due.")
    args = parser.parse_args(argv)
    scheduler = build_scheduler()
    if args.list:
        due = {job.id for job in scheduler.due()}
        for job in scheduler.jobs():
            print(f"{job.id:28} {job.schedule:14} {'due' if job.id in due else ('on' if job.enabled else 'off')}")
        return 0
    if args.job:
        return scheduler.run(args.job)
    return run_scheduled_pass()


if __name__ == "__main__":
    raise SystemExit(main())
