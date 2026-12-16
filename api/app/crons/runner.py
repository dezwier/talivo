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

Runs are recorded in `lfd_job_runs` (the history on the admin's Ops page, 30 days), which also
tells the scheduler when each job last started. Postgres locks keep two runners from overlapping:
one for `notifications`, one for the rest, so a long nightly job never delays reminders.
"""
from __future__ import annotations

import argparse
import logging
from typing import Any, Callable

from lfd_jobs import Scheduler
from lfd_jobs.runlog import SqlRunLog, advisory_lock

from app.crons.config import load_cron_config
from app.crons.jobs import (
    course_catalog,
    grammar_article_quiz,
    grammar_articles,
    grammar_breakdown_prefill,
    grammar_catalog,
    grammar_import,
    grammar_tag_lemmas,
    image_prefill,
    lemma_prefill,
    notifications,
    theory_cards,
    theory_images,
    trophies,
)
from app.crons.summary import take_run_summary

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


def _run_course_catalog(params: dict[str, Any]) -> int:
    p = _coerce_params(params)
    mp = p.get("max_pairs")
    return course_catalog.run_catalog_job(
        pairs=_optional_str_list(p.get("pairs")),
        native=_optional_str(p.get("native")),
        learning=_optional_str(p.get("learning")),
        max_pairs=int(mp) if mp is not None else None,
        older=bool(p.get("older", False)),
        dry_run=bool(p.get("dry_run", False)),
    )


def _run_theory_cards(params: dict[str, Any]) -> int:
    p = _coerce_params(params)
    mc = p.get("max_cards")
    return theory_cards.run_cards_job(
        pairs=_optional_str_list(p.get("pairs")),
        native=_optional_str(p.get("native")),
        learning=_optional_str(p.get("learning")),
        max_cards=int(mc) if mc is not None else theory_cards.DEFAULT_MAX_CARDS,  # 0 makes none
        overwrite=bool(p.get("overwrite", False)),
    )


def _run_theory_images(params: dict[str, Any]) -> int:
    p = _coerce_params(params)
    mi = p.get("max_images")
    return theory_images.run_images_job(
        pairs=_optional_str_list(p.get("pairs")),
        native=_optional_str(p.get("native")),
        learning=_optional_str(p.get("learning")),
        max_images=int(mi) if mi is not None else theory_images.DEFAULT_MAX_IMAGES,  # 0 makes none
        rerun=bool(p.get("rerun", False)),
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


def _prefill_params(params: dict[str, Any]) -> dict[str, Any]:
    """The prefill jobs' params: max_items, dry_run, and topics and languages as lists (null or
    an empty list: all)."""
    p = _coerce_params(params)

    def names(value: Any) -> list[str] | None:
        if isinstance(value, (str, int)):
            value = [value]
        out = [str(x).strip() for x in value or [] if str(x).strip()]
        return out or None

    mi = p.get("max_items", 100)
    return {
        "max_items": int(mi) if mi is not None else 100,
        "topics": names(p.get("topics")),
        "dry_run": bool(p.get("dry_run", False)),
        "languages": names(p.get("languages")),
    }


def _run_lemma_breakdown_prefill(params: dict[str, Any]) -> int:
    return grammar_breakdown_prefill.run_prefill_job(**_prefill_params(params))


def _run_image_prefill(params: dict[str, Any]) -> int:
    p = _prefill_params(params)
    p.pop("languages")  # images have no language
    return image_prefill.run_prefill_job(**p)


def _run_lemma_prefill(params: dict[str, Any]) -> int:
    return lemma_prefill.run_prefill_job(**_prefill_params(params))


_JOB_HANDLERS: dict[str, Callable[[dict[str, Any]], int]] = {
    "notifications": _run_notifications,
    "trophies": _run_trophies,
    "analytics_prune": _run_analytics_prune,
    "image_prefill": _run_image_prefill,
    "lemma_prefill": _run_lemma_prefill,
    "lemma_breakdown_prefill": _run_lemma_breakdown_prefill,
    "grammar_import": _run_grammar_import,
    "grammar_catalog": _run_grammar_catalog,
    "course_catalog": _run_course_catalog,
    "theory_cards": _run_theory_cards,
    "theory_images": _run_theory_images,
    "grammar_articles": _run_grammar_articles,
    "grammar_article_quiz": _run_grammar_article_quiz,
    "grammar_tag_lemmas": _run_grammar_tag_lemmas,
}


# Jobs that run every tick, so they get their own lock: under the main one they were skipped
# for as long as a nightly LLM job ran (01:00-05:00 UTC: everyone's evening reminders).
_FAST_JOBS = frozenset({"notifications"})


def build_scheduler(fast: bool | None = None) -> Scheduler:
    """All jobs (None), only the fast ones (True), or all but them (False), each under its own lock."""
    from app.core.database import engine

    def wanted(job_id: str) -> bool:
        return fast is None or (job_id in _FAST_JOBS) == fast

    return Scheduler(
        lambda: [job for job in load_cron_config().jobs if wanted(job.id)],
        {job_id: handler for job_id, handler in _JOB_HANDLERS.items() if wanted(job_id)},
        SqlRunLog(engine),
        summary=take_run_summary,
        lock=lambda: advisory_lock(engine, "talivo-cron-fast" if fast else "talivo-cron"),
    )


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
    fast_code = build_scheduler(fast=True).run_due()
    return build_scheduler(fast=False).run_due() or fast_code


if __name__ == "__main__":
    raise SystemExit(main())
