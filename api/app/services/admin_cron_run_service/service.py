"""Admin-started prefill runs (the Cards tab), on the shared job queue (learnfromdata
shared/jobs/SPEC.md).

A run is one `admin_prefill` job on the "admin" queue, run by `python -m app.worker --queue admin`.
Its status, cancel and exit code live on the job's row; its settings (job type, max items, the
concept ids the Cards filters matched when it started) in the payload; its live log in
`lfd_job_logs`. One active run per job type: the job's dedupe key. Finished runs go with their
jobs after 7 days.
"""

from __future__ import annotations

import asyncio
import contextlib
import uuid
from dataclasses import asdict, dataclass, fields
from typing import Any, Callable, Literal, Optional

from lfd_jobs.logs import JobLog
from lfd_jobs.queue import Cancelled, Job, JobFailed
from sqlmodel import Session

from app.core.database import engine
from app.core.exceptions import InfrastructureError
from app.core.jobs import ADMIN_QUEUE, admin_jobs
from app.services.admin_concept_service import (
    count_concepts_needing_image_prefill,
    filter_concept_ids_for_image_prefill,
    resolve_concept_ids_for_admin_filters,
    validate_concept_list_filters,
)

ALLOWED_JOB_TYPES = frozenset({"image_prefill", "lemma_prefill", "grammar_breakdown_prefill"})
KIND = "admin_prefill"
AdminCronJobType = Literal["image_prefill", "lemma_prefill", "grammar_breakdown_prefill"]

job_log = JobLog(engine)


class DuplicateRunError(Exception):
    """Another run of the same job type is already active."""


class RunNotFoundError(Exception):
    """Cron run id was not found."""


@dataclass(frozen=True)
class AdminCronFilterParams:
    from_s: Optional[str]
    to_s: Optional[str]
    entry_kinds: Optional[list[str]]
    cefr_levels: Optional[list[str]]
    word_types: Optional[list[str]]
    language_codes: Optional[list[str]]
    user_id: Optional[int]
    term_contains: Optional[str]
    description_contains: Optional[str]
    topic_ids: Optional[list[int]]
    has_image: Optional[list[int]]
    topic_visibility: Optional[list[str]]
    prefill_languages: Optional[list[str]] = None

    @classmethod
    def from_dict(cls, data: dict[str, Any]) -> "AdminCronFilterParams":
        return cls(**{f.name: data.get(f.name) for f in fields(cls)})


def _resolve_concept_ids(session: Session, filters: AdminCronFilterParams) -> set[int]:
    return resolve_concept_ids_for_admin_filters(
        session,
        from_s=filters.from_s,
        to_s=filters.to_s,
        entry_kinds=filters.entry_kinds,
        cefr_levels=filters.cefr_levels,
        word_types=filters.word_types,
        language_codes=filters.language_codes,
        user_id=filters.user_id,
        term_contains=filters.term_contains,
        description_contains=filters.description_contains,
        topic_ids=filters.topic_ids,
        has_image=filters.has_image,
        topic_visibility=filters.topic_visibility,
    )


def _resolve_prefill_concept_ids(
    session: Session,
    *,
    job_type: AdminCronJobType,
    filters: AdminCronFilterParams,
) -> set[int]:
    concept_ids = _resolve_concept_ids(session, filters)
    if job_type == "image_prefill":
        concept_ids = filter_concept_ids_for_image_prefill(concept_ids)
    return concept_ids


def _prefill_language_filter(filters: AdminCronFilterParams) -> set[str] | None:
    source = filters.prefill_languages if filters.prefill_languages is not None else filters.language_codes
    if not source:
        return None
    langs = {str(code).strip().lower() for code in source if str(code).strip()}
    return langs or None


def _matched_concept_count(
    session: Session,
    *,
    job_type: AdminCronJobType,
    concept_ids: set[int],
    filters: AdminCronFilterParams,
) -> int:
    lang_filter = _prefill_language_filter(filters)
    if job_type == "image_prefill":
        return count_concepts_needing_image_prefill(session, concept_ids)
    if job_type == "lemma_prefill":
        from app.crons.jobs.lemma_prefill import count_prefill_candidates

        return count_prefill_candidates(
            session,
            language_filter=lang_filter,
            concept_ids_allowlist=concept_ids,
            skip_existing_lemmas=True,
        )
    if job_type == "grammar_breakdown_prefill":
        from app.crons.jobs.grammar_breakdown_prefill.job import count_prefill_candidates

        return count_prefill_candidates(
            session,
            language_filter=lang_filter,
            concept_ids_allowlist=concept_ids,
            never_overwrite=True,
        )
    return len(concept_ids)


def _compute_start_run_matched_count(
    job_type: AdminCronJobType,
    filters: AdminCronFilterParams,
    *,
    concept_ids: set[int],
) -> int:
    """Count prefill candidates for a pre-resolved concept-id set."""
    with Session(engine) as session:
        return _matched_concept_count(
            session,
            job_type=job_type,
            concept_ids=concept_ids,
            filters=filters,
        )


def _run_prefill_job(
    *,
    job_type: AdminCronJobType,
    max_items: int,
    concept_ids: set[int],
    filters: AdminCronFilterParams,
    should_cancel: Callable[[], bool],
    append_log: Callable[[str], None],
) -> int:
    if job_type == "image_prefill":
        from app.crons.jobs.image_prefill import run_prefill_job

        return run_prefill_job(
            max_items=max_items,
            concept_ids_allowlist=concept_ids,
            should_cancel=should_cancel,
            log_line=append_log,
        )
    if job_type == "lemma_prefill":
        from app.crons.jobs.lemma_prefill import run_prefill_job

        lang_filter = _prefill_language_filter(filters)
        return run_prefill_job(
            max_items=max_items,
            languages=sorted(lang_filter) if lang_filter else None,
            concept_ids_allowlist=concept_ids,
            should_cancel=should_cancel,
            log_line=append_log,
            skip_existing_lemmas=True,
        )
    if job_type == "grammar_breakdown_prefill":
        from app.crons.jobs.grammar_breakdown_prefill.job import run_prefill_job

        lang_filter = _prefill_language_filter(filters)
        return run_prefill_job(
            max_items=max_items,
            languages=sorted(lang_filter) if lang_filter else None,
            concept_ids_allowlist=concept_ids,
            should_cancel=should_cancel,
            log_line=append_log,
            never_overwrite=True,
        )
    append_log(f"ERROR: unknown job_type {job_type!r}")
    return 1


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


def execute_admin_cron_run(job: Job) -> dict[str, int]:
    """The admin worker's handler: run the prefill, its output into the run's log."""
    payload = job.payload
    job_type = payload["job_type"]
    filters = AdminCronFilterParams.from_dict(payload["filters"])

    def append_log(line: str) -> None:
        job_log.append(job.id, line)

    def should_cancel() -> bool:
        return admin_jobs.cancel_requested(job)

    if job_type == "image_prefill":
        from app.services.object_storage import object_storage_enabled

        if object_storage_enabled():
            append_log("Publishing generated images to Cloudflare R2")
    capture = _LogCapture(append_log)
    try:
        # One run at a time per worker (threads=1): this redirects the process's stdout.
        with contextlib.redirect_stdout(capture), contextlib.redirect_stderr(capture):
            exit_code = _run_prefill_job(
                job_type=job_type,
                max_items=int(payload["max_items"]),
                concept_ids={int(cid) for cid in payload["concept_ids"]},
                filters=filters,
                should_cancel=should_cancel,
                append_log=append_log,
            )
    except Exception as exc:
        append_log(f"ERROR: {type(exc).__name__}: {exc}")
        exit_code = 1
    finally:
        capture.flush()
    if should_cancel():
        raise Cancelled()
    if exit_code != 0:
        raise JobFailed(f"exit code {exit_code}", result={"exit_code": exit_code})
    return {"exit_code": 0}


def _subject(job_type: str) -> str:
    return f"{KIND}:{job_type}"


def _run(job: Job) -> dict[str, Any]:
    """A run as the admin's Cards tab reads it (AdminCronRunResponse)."""
    payload = job.payload
    return {
        "id": job.id,
        "job_type": payload["job_type"],
        "status": job.status,
        "max_items": payload["max_items"],
        "matched_concept_count": payload.get("matched_concept_count", 0),
        "admin_user_id": payload["admin_user_id"],
        "exit_code": job.result.get("exit_code") if isinstance(job.result, dict) else None,
        "stats": None,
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
    session: Session,
    *,
    job_type: AdminCronJobType,
    max_items: int,
    filters: AdminCronFilterParams,
    admin_user_id: int,
) -> dict[str, Any]:
    if job_type not in ALLOWED_JOB_TYPES:
        raise ValueError(f"invalid job_type: {job_type}")
    validate_concept_list_filters(entry_kinds=filters.entry_kinds, sort_by="id", sort_dir="asc")
    active = admin_jobs.latest(_subject(job_type), active_only=True)
    if active is not None:
        raise DuplicateRunError(f"{job_type} is already running (run_id={active.id})")

    concept_ids = _resolve_prefill_concept_ids(session, job_type=job_type, filters=filters)
    matched_count = await asyncio.to_thread(
        _compute_start_run_matched_count, job_type, filters, concept_ids=concept_ids
    )
    payload = {
        "job_type": job_type,
        "max_items": max_items,
        "matched_concept_count": matched_count,
        "admin_user_id": admin_user_id,
        "filters": asdict(filters),
        "concept_ids": sorted(concept_ids),
    }
    run_id = str(uuid.uuid4())
    try:
        job_id = await asyncio.to_thread(
            admin_jobs.enqueue, KIND, payload, queue=ADMIN_QUEUE, subject=_subject(job_type),
            owner=str(admin_user_id), dedupe_key=_subject(job_type), job_id=run_id,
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
