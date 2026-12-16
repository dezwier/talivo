"""Admin-started prefill runs (the Cards and Guides tabs' generate buttons), on the shared job
queue (learnfromdata shared/jobs/SPEC.md).

A run is one `admin_prefill` job on the "admin" queue, run by `python -m app.worker --queue admin`.
When it starts, the candidates under the tab's filters are listed (``admin_cards.candidates``) and
the first ``max_items`` go in the payload (the Guides tab's lessons and quizzes:
``guide_queue.candidate_ids`` under its pair and level filters); the worker hands exactly those to the nightly prefill
job. Its status, cancel and exit code live on the job's row, its progress (done, failed, total) in
the row's progress, its live log in `lfd_job_logs`. One active run per job type: the job's dedupe
key. Finished runs go with their jobs after 7 days.
"""

from __future__ import annotations

import asyncio
import contextlib
import time
import uuid
from typing import Any, Callable, Literal, Optional

from lfd_jobs.logs import JobLog
from lfd_jobs.queue import Cancelled, Job, JobFailed
from sqlmodel import Session

from app.core.database import engine
from app.core.exceptions import InfrastructureError
from app.core.jobs import ADMIN_QUEUE, admin_jobs, admin_worker_stopping
from app.services.admin_cards.candidates import JobKind, candidates_for
from app.services.admin_cards.filters import CardsFilter
from app.services.course_service.queue import card_candidates, image_candidates
from app.services.course_service.queue import catalog_pairs as course_catalog_pairs
from app.services.grammar_catalog_service.guide_catalog import catalog_queue
from app.services.grammar_catalog_service.guide_queue import GuideKind, candidate_ids

# grammar_breakdown_prefill: the lemma breakdown prefill's old name, from an admin older than it.
AdminCronJobType = Literal[
    "image_prefill", "lemma_prefill", "lemma_breakdown_prefill", "grammar_breakdown_prefill",
    "grammar_articles", "grammar_article_quiz", "grammar_catalog", "course_catalog", "theory_cards",
    "theory_images",
]
JOB_KINDS: dict[str, JobKind | GuideKind | str] = {
    "image_prefill": "image",
    "lemma_prefill": "lemma",
    "lemma_breakdown_prefill": "breakdown",
    "grammar_breakdown_prefill": "breakdown",
    "grammar_articles": "lesson",
    "grammar_article_quiz": "quiz",
    "grammar_catalog": "catalog",
    "course_catalog": "course_catalog",
    "theory_cards": "theory_card",
    "theory_images": "theory_image",
}
GUIDE_JOBS = {
    "grammar_articles": "app.crons.jobs.grammar_articles",
    "grammar_article_quiz": "app.crons.jobs.grammar_article_quiz",
    "grammar_catalog": "app.crons.jobs.grammar_catalog",
    "course_catalog": "app.crons.jobs.course_catalog",
    "theory_cards": "app.crons.jobs.theory_cards",
    "theory_images": "app.crons.jobs.theory_images",
}
KIND = "admin_prefill"
PROGRESS_EVERY_SECONDS = 1.0

job_log = JobLog(engine)


class DuplicateRunError(Exception):
    """Another run of the same job type is already active."""


class RunNotFoundError(Exception):
    """Cron run id was not found."""


def _candidates(job_type: str, filters: CardsFilter) -> list[tuple]:
    with Session(engine) as session:
        kind = JOB_KINDS[job_type]
        if kind == "catalog":
            stems = catalog_queue(session, natives=filters.natives, learnings=filters.languages, older=True)
            return [(stem,) for stem in stems]
        if kind in ("lesson", "quiz"):
            ids = candidate_ids(
                session, kind, natives=filters.natives, learnings=filters.languages, cefr=filters.cefr,
            )
            return [(i,) for i in ids]
        if kind == "course_catalog":
            pairs = course_catalog_pairs(session, natives=filters.natives, learnings=filters.languages, older=True)
            return [(p.stem,) for p in pairs]
        if kind == "theory_card":
            ids = card_candidates(session, natives=filters.natives, learnings=filters.languages, cefr=filters.cefr)
            return [(i,) for i in ids]
        if kind == "theory_image":
            ids = image_candidates(session, natives=filters.natives, learnings=filters.languages, cefr=filters.cefr)
            return [(i,) for i in ids]
        return candidates_for(session, kind, filters)


def _run_prefill_job(job_type: str, items: list[tuple], **hooks: Any) -> int:
    """The nightly job, on exactly these items."""
    if job_type in GUIDE_JOBS:
        import importlib

        module = importlib.import_module(GUIDE_JOBS[job_type])
        if job_type in ("grammar_catalog", "course_catalog"):
            return module.run_items_job([str(item[0]) for item in items], **hooks)
        return module.run_items_job([int(item[0]) for item in items], **hooks)
    if job_type == "image_prefill":
        from app.crons.jobs.image_prefill import run_prefill_job
    elif job_type == "lemma_prefill":
        from app.crons.jobs.lemma_prefill import run_prefill_job
    else:
        from app.crons.jobs.grammar_breakdown_prefill.job import run_prefill_job
    return run_prefill_job(max_items=len(items), items=items, **hooks)


class _LogCapture:
    """Lines written to stdout/stderr, into the run's log."""

    def __init__(self, append: Callable[[str], None]):
        self._append = append
        self._buf = ""

    def write(self, text: str) -> int:
        self._buf += text
        while "\n" in self._buf:
            line, self._buf = self._buf.split("\n", 1)
            if line:
                self._append(line)
        return len(text)

    def flush(self) -> None:
        if self._buf:
            self._append(self._buf)
            self._buf = ""


class _Progress:
    """Counts made and failed items onto the job row, at most once a second (and at the end)."""

    def __init__(self, job: Job, total: int):
        self.job = job
        self.state = {"done": 0, "failed": 0, "total": total}
        self._saved_at = 0.0

    def item(self, ok: bool) -> None:
        self.state["done" if ok else "failed"] += 1
        if time.monotonic() - self._saved_at >= PROGRESS_EVERY_SECONDS:
            self.save()

    def save(self) -> None:
        self._saved_at = time.monotonic()
        with contextlib.suppress(Exception):  # a lost lease ends the run elsewhere
            admin_jobs.progress(self.job, self.state)


def execute_admin_cron_run(job: Job) -> dict[str, int]:
    """The admin worker's handler: run the prefill on the run's items, its output into the log."""
    payload = job.payload
    job_type = payload["job_type"]
    items = [tuple(item) for item in payload["items"]]
    progress = _Progress(job, len(items))

    def append_log(line: str) -> None:
        job_log.append(job.id, line)

    def should_cancel() -> bool:
        # A deploy stops the run between items too: its container is killed seconds later.
        return admin_worker_stopping.is_set() or admin_jobs.cancel_requested(job)

    capture = _LogCapture(append_log)
    try:
        # One run at a time per worker (threads=1): this redirects the process's stdout.
        with contextlib.redirect_stdout(capture), contextlib.redirect_stderr(capture):
            exit_code = _run_prefill_job(
                job_type, items,
                should_cancel=should_cancel, log_line=append_log, on_item=progress.item,
            )
    except Exception as exc:
        append_log(f"ERROR: {type(exc).__name__}: {exc}")
        exit_code = 1
    finally:
        capture.flush()
        progress.save()
    if admin_jobs.cancel_requested(job):
        raise Cancelled()
    if admin_worker_stopping.is_set():
        append_log("Stopped by a deploy: run it again.")
        raise JobFailed("Stopped by a deploy: run it again", code="DEPLOY_STOPPED")
    if exit_code != 0:
        raise JobFailed(f"exit code {exit_code}", result={"exit_code": exit_code})
    return {"exit_code": 0}


def _subject(job_type: str) -> str:
    return f"{KIND}:{job_type}"


def _run(job: Job) -> dict[str, Any]:
    """A run as the admin's Cards tab reads it (AdminCronRunResponse)."""
    payload = job.payload
    progress = job.progress or {}
    total = len(payload.get("items") or [])
    return {
        "id": job.id,
        "job_type": payload["job_type"],
        "status": job.status,
        "max_items": payload["max_items"],
        "candidate_count": payload.get("candidate_count", total),
        "total": total,
        "done": int(progress.get("done", 0)),
        "failed": int(progress.get("failed", 0)),
        "filters": payload.get("filters") or {},
        "admin_user_id": payload["admin_user_id"],
        "exit_code": job.result.get("exit_code") if isinstance(job.result, dict) else None,
        "error": job.error,
        "cancel_requested": job.cancel_requested,
        "started_at": job.created_at,
        "finished_at": job.finished_at,
    }


def _job(run_id: str) -> Job:
    job = admin_jobs.get(run_id)
    if job is None or job.kind != KIND:
        raise RunNotFoundError(run_id)
    return job


async def start_run(
    *,
    job_type: AdminCronJobType,
    max_items: int,
    filters: CardsFilter,
    admin_user_id: int,
) -> dict[str, Any]:
    if job_type not in JOB_KINDS:
        raise ValueError(f"invalid job_type: {job_type}")
    active = admin_jobs.latest(_subject(job_type), active_only=True)
    if active is not None:
        raise DuplicateRunError(f"{job_type} is already running (run_id={active.id})")

    candidates = await asyncio.to_thread(_candidates, job_type, filters)
    if not candidates:
        raise ValueError("Nothing to generate under these filters")
    items = [list(item) for item in candidates[:max_items]]
    payload = {
        "job_type": job_type,
        "max_items": max_items,
        "candidate_count": len(candidates),
        "admin_user_id": admin_user_id,
        "filters": filters.as_dict(),
        "items": items,
    }
    run_id = str(uuid.uuid4())
    try:
        job_id = await asyncio.to_thread(
            admin_jobs.enqueue, KIND, payload, queue=ADMIN_QUEUE, subject=_subject(job_type),
            owner=str(admin_user_id), dedupe_key=_subject(job_type), job_id=run_id,
            progress={"done": 0, "failed": 0, "total": len(items)},
        )
    except Exception as exc:
        raise InfrastructureError("Could not queue the admin prefill run") from exc
    if job_id != run_id:  # started by someone else just now
        raise DuplicateRunError(f"{job_type} is already running (run_id={job_id})")
    return get_run(run_id)


def get_run(run_id: str) -> Optional[dict[str, Any]]:
    try:
        return _run(_job(run_id))
    except RunNotFoundError:
        return None


def list_runs(*, limit: int = 10) -> list[dict[str, Any]]:
    return [_run(job) for job in admin_jobs.find(queue=ADMIN_QUEUE, kinds=[KIND], limit=limit)]


def get_logs(run_id: str, *, cursor: int = 0) -> dict[str, Any]:
    job = _job(run_id)
    lines, next_cursor = job_log.read(run_id, cursor)
    return {"lines": lines, "cursor": next_cursor, "status": job.status, "done": not job.active}


def request_cancel(run_id: str) -> dict[str, Any]:
    """Pending: cancelled now. Running: asks the run to stop; asked again: ends it now."""
    job = _job(run_id)
    if not job.active:
        return _run(job)
    if job.status == "pending":
        job_log.append(run_id, "Cancelled while queued.")
    elif job.cancel_requested:
        job_log.append(run_id, "Force-cancelled from admin.")
    else:
        job_log.append(run_id, "Cancel requested; stopping as soon as the current step finishes.")
    return _run(admin_jobs.cancel(run_id, force=job.cancel_requested) or job)
