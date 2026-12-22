"""Admin-started prefill runs (the Cards and Course tabs' generate buttons), on the shared job
queue (learnfromdata shared/jobs/SPEC.md).

A run is one `admin_prefill` job on the "admin" queue, run by `python -m app.worker --queue admin`.
When it starts, the candidates under the tab's filters are listed (``admin_cards.candidates``; the
Course tab's: ``course_service/queue.py`` under its pair and level filters) and the first
``max_items`` go in the payload; the worker hands exactly those to the nightly prefill job. Its status, cancel and exit code live on the job's row, its progress (done, failed, total) in
the row's progress, its live log in `lfd_job_logs`. One active run per job type: the job's dedupe
key. Finished runs go with their jobs after 7 days.
"""

from __future__ import annotations

import asyncio
import contextlib
import logging
import time
import uuid
from typing import Any, Callable, Literal, Optional

from lfd_jobs.logs import JobLog
from lfd_jobs.queue import Cancelled, Job, JobFailed
from sqlmodel import Session

from app.core.database import engine
from app.core.exceptions import InfrastructureError
from app.core.jobs import ADMIN_QUEUE, admin_jobs, admin_worker_stopping
from app.services.admin_cards.candidates import JobKind, still_to_make, work_for
from app.services.admin_cards.filters import CardsFilter
from app.services.course_service.queue import card_candidates, catalog_pairs
from app.services.generation_models import resolve_model, using_model

logger = logging.getLogger(__name__)

JOB_KINDS: dict[str, JobKind | str] = {
    "vocab_image": "image",
    "vocab_lemma": "lemma",
    "vocab_breakdown": "breakdown",
    "theory_catalog": "theory_catalog",
    "theory_card": "theory_card",
}
# The jobs' old names, from an admin older than them or a run queued before they changed.
OLD_JOB_TYPES = {
    "image_prefill": "vocab_image",
    "lemma_prefill": "vocab_lemma",
    "lemma_breakdown_prefill": "vocab_breakdown",
    "grammar_breakdown_prefill": "vocab_breakdown",
    "course_catalog": "theory_catalog",
    "theory_cards": "theory_card",
}


def job_type_of(name: str | None) -> str | None:
    """The job type's current name (an old one's new name)."""
    return OLD_JOB_TYPES.get(name or "", name)


COURSE_JOBS = {
    "theory_catalog": "app.crons.jobs.theory_catalog",
    "theory_card": "app.crons.jobs.theory_card",
}
KIND = "admin_prefill"
PROGRESS_EVERY_SECONDS = 1.0
ALIVE_EVERY_SECONDS = 60.0

job_log = JobLog(engine)


class DuplicateRunError(Exception):
    """Another run of the same job type is already active."""


class RunNotFoundError(Exception):
    """Cron run id was not found."""


def _work(job_type: str, filters: CardsFilter, max_items: int) -> tuple[list[tuple], int]:
    """A run's items (the first ``max_items`` candidates) and how many candidates there are."""
    if job_type in COURSE_JOBS:
        items = _course_candidates(job_type, filters)
        return items[:max_items], len(items)
    with Session(engine) as session:
        return work_for(session, JOB_KINDS[job_type], filters, max_items)


def _still_to_make(job_type: str, filters: CardsFilter, items: list[tuple]) -> set[tuple]:
    if job_type in COURSE_JOBS:
        return set(_course_candidates(job_type, filters)) & set(items)
    with Session(engine) as session:
        return still_to_make(session, JOB_KINDS[job_type], filters, items)


def _course_candidates(job_type: str, filters: CardsFilter) -> list[tuple]:
    with Session(engine) as session:
        kind = JOB_KINDS[job_type]
        if kind == "theory_catalog":
            pairs = catalog_pairs(
                session, natives=filters.natives, learnings=filters.languages, older=True,
                users_only=filters.user_languages, model=filters.model, prompt_filter=filters.prompt_status,
                stale_prompts=filters.stale_prompts,
            )
            return [(p.stem,) for p in pairs]
        ids = card_candidates(
            session, natives=filters.natives, learnings=filters.languages, cefr=filters.cefr,
            users_only=filters.user_languages, model=filters.model, prompt_filter=filters.prompt_status,
            stale_prompts=filters.stale_prompts,
        )
        return [(i,) for i in ids]


def _run_prefill_job(job_type: str, items: list[tuple], **hooks: Any) -> int:
    """The nightly job, on exactly these items. A job type
    this API no longer has (a run queued before its job was removed) raises ValueError: the run
    fails with that in its log."""
    if job_type in COURSE_JOBS:
        import importlib

        module = importlib.import_module(COURSE_JOBS[job_type])
        if job_type == "theory_catalog":
            return module.run_items_job([str(item[0]) for item in items], **hooks)
        return module.run_items_job([int(item[0]) for item in items], **hooks)
    if job_type == "vocab_image":
        from app.crons.jobs.vocab_image import run_prefill_job
    elif job_type == "vocab_lemma":
        from app.crons.jobs.vocab_lemma import run_prefill_job
    elif job_type == "vocab_breakdown":
        from app.crons.jobs.vocab_breakdown.job import run_prefill_job
    else:
        raise ValueError(f"job type {job_type!r} no longer exists")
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

    def alive(self) -> None:
        """Renew the run's lease while its model calls take long (no item is done yet)."""
        if time.monotonic() - self._saved_at >= ALIVE_EVERY_SECONDS:
            self.save()


def execute_admin_cron_run(job: Job) -> dict[str, int]:
    """The admin worker's handler: run the prefill on the run's items, its output into the log."""
    payload = job.payload
    job_type = job_type_of(payload["job_type"])
    items = [tuple(item) for item in payload["items"]]
    progress = _Progress(job, len(items))

    def append_log(line: str) -> None:
        job_log.append(job.id, line)

    def should_cancel() -> bool:
        progress.alive()  # a run that asks is running
        # A deploy stops the run between items too: its container is killed seconds later.
        return admin_worker_stopping.is_set() or admin_jobs.cancel_requested(job)

    capture = _LogCapture(append_log)
    try:
        # One run at a time per worker (threads=1): this redirects the process's stdout.
        with (
            contextlib.redirect_stdout(capture), contextlib.redirect_stderr(capture),
            using_model(job_type, payload.get("generation_model")),
        ):
            refresh = {}
            saved_filters = payload.get("filters") or {}
            stale = bool(saved_filters.get("stale_prompts")) and not saved_filters.get("prompt_status")
            if (saved_filters.get("prompt_status") or stale) and job_type != "vocab_image":
                filters = CardsFilter.build(**saved_filters)
                # A queued job may outlive a deployment or another refresh.
                eligible = _still_to_make(job_type, filters, items)
                for item in items:
                    if item not in eligible:
                        progress.item(True)
                items = [item for item in items if item in eligible]
                # The current model's work is made again in place. A catalog whose only fault is
                # its instructions keeps its learners (as a prompt refresh); the others are
                # replaced as ever.
                refresh["stale_prompts" if stale and job_type == "theory_catalog" else "rerun"] = True
            exit_code = _run_prefill_job(
                job_type, items, **refresh, should_cancel=should_cancel, log_line=append_log, on_item=progress.item,
            ) if items else 0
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
        "job_type": job_type_of(payload["job_type"]),
        "status": job.status,
        "max_items": payload["max_items"],
        "generation_model": payload.get("generation_model"),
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


def _known(job: Job) -> bool:
    """A run of a job type this API still has (runs of removed ones stay in the table a week)."""
    return job_type_of((job.payload or {}).get("job_type")) in JOB_KINDS


def _job(run_id: str) -> Job:
    job = admin_jobs.get(run_id)
    if job is None or job.kind != KIND or not _known(job):
        raise RunNotFoundError(run_id)
    return job


async def start_run(
    *,
    job_type: str,
    max_items: int,
    filters: CardsFilter,
    admin_user_id: int,
    generation_model: str | None = None,
) -> dict[str, Any]:
    job_type = job_type_of(job_type)
    if job_type not in JOB_KINDS:
        raise ValueError(f"invalid job_type: {job_type}")
    active = admin_jobs.latest(_subject(job_type), active_only=True)
    if active is not None:
        raise DuplicateRunError(f"{job_type} is already running (run_id={active.id})")

    selected = resolve_model(job_type, generation_model)
    with using_model(job_type, selected):
        items, candidate_count = await asyncio.to_thread(_work, job_type, filters, max_items)
    if not items:
        raise ValueError("Nothing to generate under these filters")
    payload = {
        "job_type": job_type,
        "generation_model": selected,
        "max_items": max_items,
        "candidate_count": candidate_count,
        "admin_user_id": admin_user_id,
        "filters": filters.as_dict(),
        "items": [list(item) for item in items],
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
    runs = []
    for job in admin_jobs.find(queue=ADMIN_QUEUE, kinds=[KIND], limit=limit):
        if _known(job):
            runs.append(_run(job))
        else:
            logger.info("Admin run %s of a removed job type %r left out", job.id, (job.payload or {}).get("job_type"))
    return runs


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
