"""Admin-triggered prefill cron runs with live logs and cancel support."""

from __future__ import annotations

import asyncio
import contextlib
import json
import os
import sys
import threading
import time
import uuid
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Any, Callable, Literal, Optional

from sqlalchemy import desc, select
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.core.exceptions import InfrastructureError
from app.services.admin_concept_service import (
    count_concepts_needing_image_prefill,
    filter_concept_ids_for_image_prefill,
    resolve_concept_ids_for_admin_filters,
    validate_concept_list_filters,
)
from app.services.admin_cron_run_store import (
    ACTIVE_STATUSES,
    _LogCapture,
    _MemoryRunStore,
    _RedisRunStore,
    _RunStore,
    _StdoutTee,
)
from app.utils.railway_remote import is_railway_runtime

ALLOWED_JOB_TYPES = frozenset(
    {"image_prefill", "lemma_prefill", "grammar_breakdown_prefill"}
)
RUN_TTL_SECONDS = 7 * 24 * 3600
ADMIN_CRON_QUEUE_NAME = "admin_cron"
AdminCronJobType = Literal[
    "image_prefill", "lemma_prefill", "grammar_breakdown_prefill"
]
AdminCronRunStatus = Literal[
    "pending", "running", "completed", "failed", "cancelled"
]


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


_store: Optional[_RunStore] = None
_store_lock = threading.Lock()
# Prefill jobs capture output via contextlib.redirect_stdout, which replaces process-global
# sys.stdout. Only one admin cron run may execute at a time per worker process.
_ADMIN_CRON_EXEC_LOCK = threading.Lock()
_BACKGROUND_THREAD_LOCK = threading.Lock()
_BACKGROUND_THREADS: set[threading.Thread] = set()


def _get_store() -> _RunStore:
    global _store
    with _store_lock:
        if _store is None:
            if settings.redis_url:
                _store = _RedisRunStore(settings.redis_url)
            else:
                _store = _MemoryRunStore()
        return _store


def reset_admin_cron_run_store_for_tests(store: Optional[_RunStore] = None) -> None:
    """Replace the global store (tests only)."""
    global _store
    with _store_lock:
        _store = store or _MemoryRunStore()


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


def _is_production_environment() -> bool:
    env = os.getenv("ENVIRONMENT", "production").strip().lower()
    return env not in ("development", "dev", "local", "test")


def _require_redis_for_admin_cron() -> None:
    if not settings.redis_url and _is_production_environment():
        raise InfrastructureError(
            "Admin cron prefill requires REDIS_URL and the admin cron worker service"
        )


def _filters_from_dict(data: dict[str, Any]) -> AdminCronFilterParams:
    return AdminCronFilterParams(
        from_s=data.get("from_s"),
        to_s=data.get("to_s"),
        entry_kinds=data.get("entry_kinds"),
        cefr_levels=data.get("cefr_levels"),
        word_types=data.get("word_types"),
        language_codes=data.get("language_codes"),
        user_id=data.get("user_id"),
        term_contains=data.get("term_contains"),
        description_contains=data.get("description_contains"),
        topic_ids=data.get("topic_ids"),
        has_image=data.get("has_image"),
        topic_visibility=data.get("topic_visibility"),
        prefill_languages=data.get("prefill_languages"),
    )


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


def _filters_to_storage_dict(
    filters: AdminCronFilterParams,
    concept_ids: set[int],
) -> dict[str, Any]:
    payload = dict(filters.__dict__)
    payload["resolved_concept_ids"] = sorted(concept_ids)
    return payload


def _concept_ids_from_run(
    run: dict[str, Any],
    *,
    job_type: AdminCronJobType,
    filters: AdminCronFilterParams,
) -> set[int]:
    for source in (run.get("filters"),):
        if isinstance(source, dict):
            stored = source.get("resolved_concept_ids")
            if isinstance(stored, list):
                return {int(cid) for cid in stored}
    filters_json = run.get("filters_json")
    if isinstance(filters_json, str):
        parsed = json.loads(filters_json)
        stored = parsed.get("resolved_concept_ids")
        if isinstance(stored, list):
            return {int(cid) for cid in stored}
    with Session(engine) as session:
        return _resolve_prefill_concept_ids(session, job_type=job_type, filters=filters)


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


def _execute_run(
    *,
    run_id: str,
    job_type: AdminCronJobType,
    max_items: int,
    concept_ids: set[int],
    filters: AdminCronFilterParams,
    tee_stdout: bool = False,
) -> None:
    store = _get_store()
    if store.is_cancel_requested(run_id):
        store.append_log(run_id, "Cancelled before execution started.")
        store.update_run(
            run_id,
            status="cancelled",
            exit_code=0,
            finished_at=_utcnow(),
        )
        store.clear_active_run(job_type, run_id)
        return
    store.update_run(run_id, status="running")

    def append_log(line: str) -> None:
        store.append_log(run_id, line)

    def should_cancel() -> bool:
        return store.is_cancel_requested(run_id)

    exit_code = 1
    stats: dict[str, Any] | None = None
    capture = _LogCapture(append_log, mirror=sys.stdout if tee_stdout else None)
    try:
        with contextlib.redirect_stdout(capture), contextlib.redirect_stderr(capture):
            exit_code = _run_prefill_job(
                job_type=job_type,
                max_items=max_items,
                concept_ids=concept_ids,
                filters=filters,
                should_cancel=should_cancel,
                append_log=append_log,
            )
    except Exception as exc:
        append_log(f"ERROR: {type(exc).__name__}: {exc}")
        exit_code = 1
    finally:
        capture.flush()
        if store.is_cancel_requested(run_id):
            status: AdminCronRunStatus = "cancelled"
        elif exit_code == 0:
            status = "completed"
        else:
            status = "failed"
        store.update_run(
            run_id,
            status=status,
            exit_code=exit_code,
            stats_json=json.dumps(stats) if stats else None,
            finished_at=_utcnow(),
        )
        store.clear_active_run(job_type, run_id)


def execute_admin_cron_run(run_id: str, *, tee_stdout: bool = False) -> None:
    """Load a run from the store and execute its prefill job (worker entrypoint)."""
    store = _get_store()
    wait_deadline = time.monotonic() + 30.0
    while True:
        run = store.get_run(run_id)
        if run is None:
            return
        if run.get("status") not in ACTIVE_STATUSES:
            return
        if run.get("cancel_requested"):
            store.append_log(run_id, "Skipped: cancel was requested before this run started.")
            store.update_run(
                run_id,
                status="cancelled",
                exit_code=0,
                finished_at=_utcnow(),
            )
            store.clear_active_run(str(run["job_type"]), run_id)
            return
        run_started_at = run.get("started_at")
        run_id_key = str(run.get("id") or run_id)
        has_older_active = False
        for candidate in store.list_runs(limit=200):
            if str(candidate.get("id")) == run_id:
                continue
            if candidate.get("status") not in ACTIVE_STATUSES:
                continue
            candidate_started_at = candidate.get("started_at")
            candidate_id_key = str(candidate.get("id") or "")
            if candidate_started_at is None or run_started_at is None:
                if candidate_id_key < run_id_key:
                    has_older_active = True
                    break
                continue
            if (
                candidate_started_at < run_started_at
                or (
                    candidate_started_at == run_started_at
                    and candidate_id_key < run_id_key
                )
            ):
                has_older_active = True
                break
        if not has_older_active:
            break
        if time.monotonic() >= wait_deadline:
            store.append_log(
                run_id,
                "WARN: exceeded queue wait timeout; executing out of order.",
            )
            break
        time.sleep(0.01)

    filters_raw = run.get("filters")
    if not isinstance(filters_raw, dict):
        filters_json = run.get("filters_json")
        if isinstance(filters_json, str):
            filters_raw = json.loads(filters_json)
        else:
            filters_raw = {}
    filters = _filters_from_dict(filters_raw)
    job_type = run["job_type"]
    max_items = int(run["max_items"])

    concept_ids = _concept_ids_from_run(run, job_type=job_type, filters=filters)

    if job_type == "image_prefill":
        from app.core.config import settings as app_settings
        from app.services.object_storage import object_storage_enabled as r2_on
        from app.utils.assets_utils import ensure_concept_assets_directory

        if r2_on():
            store.append_log(run_id, "Publishing generated images to object storage (R2)")
        else:
            try:
                assets_root = ensure_concept_assets_directory()
                if tee_stdout:
                    store.append_log(run_id, f"Assets directory: {assets_root}")
            except OSError as exc:
                store.append_log(run_id, f"Assets directory not writable: {exc}")
            publish_base = (app_settings.assets_publish_base_url or "").strip()
            if publish_base:
                store.append_log(run_id, f"Publishing generated images to web API: {publish_base}")
            elif is_railway_runtime():
                store.append_log(
                    run_id,
                    "ERROR: Set AWS_S3_BUCKET (R2) or ASSETS_PUBLISH_BASE_URL on this admin cron worker.",
                )

    with _ADMIN_CRON_EXEC_LOCK:
        _execute_run(
            run_id=run_id,
            job_type=job_type,
            max_items=max_items,
            concept_ids=concept_ids,
            filters=filters,
            tee_stdout=tee_stdout,
        )


def _mark_run_failed(run_id: str, job_type: AdminCronJobType, error: str) -> None:
    store = _get_store()
    store.append_log(run_id, f"ERROR: {error}")
    store.update_run(
        run_id,
        status="failed",
        exit_code=1,
        finished_at=_utcnow(),
    )
    store.clear_active_run(job_type, run_id)


def _dispatch_admin_cron_run_in_thread(run_id: str) -> None:
    """Test/local fallback when ARQ is unavailable."""
    def _runner() -> None:
        try:
            execute_admin_cron_run(run_id=run_id, tee_stdout=True)
        finally:
            with _BACKGROUND_THREAD_LOCK:
                _BACKGROUND_THREADS.discard(threading.current_thread())

    thread = threading.Thread(
        target=_runner,
        daemon=True,
        name=f"admin-cron-{run_id[:8]}",
    )
    with _BACKGROUND_THREAD_LOCK:
        _BACKGROUND_THREADS.add(thread)
    thread.start()


def wait_for_background_admin_cron_threads_for_tests(timeout_seconds: float = 10.0) -> None:
    """Best-effort join of fallback background runs (tests only)."""
    deadline = time.monotonic() + timeout_seconds
    while True:
        with _BACKGROUND_THREAD_LOCK:
            threads = [t for t in _BACKGROUND_THREADS if t.is_alive()]
        if not threads:
            return
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            return
        for thread in threads:
            thread.join(timeout=min(0.1, remaining))


async def enqueue_admin_cron_run(
    arq_redis: Any,
    run_id: str,
    *,
    job_type: AdminCronJobType,
) -> None:
    """Enqueue admin prefill execution on the dedicated admin_cron ARQ queue."""
    _ = job_type
    await arq_redis.enqueue_job(
        "admin_cron_prefill_task",
        run_id,
        _queue_name=ADMIN_CRON_QUEUE_NAME,
    )


async def start_run(
    session: Session,
    *,
    arq_redis: Any,
    job_type: AdminCronJobType,
    max_items: int,
    filters: AdminCronFilterParams,
    admin_user_id: int,
) -> dict[str, Any]:
    if job_type not in ALLOWED_JOB_TYPES:
        raise ValueError(f"invalid job_type: {job_type}")

    _require_redis_for_admin_cron()
    validate_concept_list_filters(entry_kinds=filters.entry_kinds, sort_by="id", sort_dir="asc")

    store = _get_store()
    active_id = store.get_active_run_id(job_type)
    if active_id is not None:
        active = store.get_run(active_id)
        if active and active.get("status") in ACTIVE_STATUSES:
            raise DuplicateRunError(f"{job_type} is already running (run_id={active_id})")

    concept_ids = _resolve_prefill_concept_ids(session, job_type=job_type, filters=filters)
    matched_count = await asyncio.to_thread(
        lambda: _compute_start_run_matched_count(
            job_type,
            filters,
            concept_ids=concept_ids,
        ),
    )
    run_id = str(uuid.uuid4())
    started_at = _utcnow()
    run_row = {
        "id": run_id,
        "job_type": job_type,
        "status": "pending",
        "max_items": max_items,
        "matched_concept_count": matched_count,
        "admin_user_id": admin_user_id,
        "exit_code": None,
        "stats_json": None,
        "filters_json": json.dumps(_filters_to_storage_dict(filters, concept_ids)),
        "cancel_requested": False,
        "started_at": started_at,
        "finished_at": None,
    }
    store.create_run(run_row)
    store.set_active_run(job_type, run_id)

    if arq_redis is not None:
        try:
            await enqueue_admin_cron_run(arq_redis, run_id, job_type=job_type)
        except Exception as exc:
            _mark_run_failed(run_id, job_type, f"Failed to enqueue admin cron job: {exc}")
            raise InfrastructureError(
                "Admin cron prefill requires REDIS_URL and the admin cron worker service"
            ) from exc
    else:
        _dispatch_admin_cron_run_in_thread(run_id)

    return get_run(run_id) or run_row


def get_run(run_id: str) -> Optional[dict[str, Any]]:
    return _get_store().get_run(run_id)


def list_runs(*, limit: int = 10) -> list[dict[str, Any]]:
    store = _get_store()
    recent = store.list_runs(limit=limit)
    by_id: dict[str, dict[str, Any]] = {str(row["id"]): row for row in recent}

    for job_type in ALLOWED_JOB_TYPES:
        active_id = store.get_active_run_id(job_type)
        if not active_id or active_id in by_id:
            continue
        active = store.get_run(active_id)
        if active is None or active.get("status") not in ACTIVE_STATUSES:
            store.clear_active_run(job_type, active_id)
            continue
        by_id[active_id] = active

    merged = sorted(by_id.values(), key=lambda row: row.get("started_at") or "", reverse=True)
    active_rows = [row for row in merged if row.get("status") in ACTIVE_STATUSES]
    inactive_rows = [row for row in merged if row.get("status") not in ACTIVE_STATUSES]
    return active_rows + inactive_rows[:limit]


def get_logs(run_id: str, *, cursor: int = 0) -> dict[str, Any]:
    run = get_run(run_id)
    if run is None:
        raise RunNotFoundError(run_id)
    lines, next_cursor = _get_store().get_logs(run_id, cursor)
    status = run.get("status", "unknown")
    done = status not in ACTIVE_STATUSES
    return {
        "lines": lines,
        "cursor": next_cursor,
        "status": status,
        "done": done,
    }


def request_cancel(run_id: str) -> dict[str, Any]:
    run = get_run(run_id)
    if run is None:
        raise RunNotFoundError(run_id)
    if run.get("status") not in ACTIVE_STATUSES:
        return run
    store = _get_store()
    if run.get("status") == "pending":
        store.append_log(run_id, "Cancelled while queued.")
        store.update_run(
            run_id,
            status="cancelled",
            exit_code=0,
            finished_at=_utcnow(),
        )
        store.clear_active_run(str(run["job_type"]), run_id)
        updated = get_run(run_id)
        return updated or run
    if run.get("cancel_requested"):
        store.append_log(run_id, "Force-cancelled from admin.")
        store.update_run(
            run_id,
            status="cancelled",
            exit_code=0,
            finished_at=_utcnow(),
        )
        store.clear_active_run(str(run["job_type"]), run_id)
        updated = get_run(run_id)
        return updated or run
    store.request_cancel(run_id)
    store.append_log(run_id, "Cancel requested; stopping as soon as the current step finishes.")
    updated = get_run(run_id)
    return updated or run
