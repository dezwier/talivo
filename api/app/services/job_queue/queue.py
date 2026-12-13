"""
Heavy jobs (lemma, image, grammar breakdown, lemma audio, practice quiz) go on the shared
lfd-jobs queue: a row in `lfd_jobs`, run by the worker service (`app/worker.py`).

Each job's payload holds the task arguments (`args`) and the fields its status shows (`info`:
term, concept_id, job_type, ...). `get_job_status` returns the same JSON as before:
job_id, status (pending | processing | completed | failed), the `info` fields, created_at,
started_at, completed_at, result, error.
"""
from __future__ import annotations

import asyncio
import logging
from typing import Any, Dict, List, Optional

from lfd_jobs.queue import Job

from app.core.jobs import USER_QUEUE, jobs

logger = logging.getLogger(__name__)

# Learners wait on lemmas while creating a card; top-ups and prefills can wait.
PRIORITY_INTERACTIVE = 10
PRIORITY_BACKGROUND = 0


async def _enqueue(kind: str, args: Dict[str, Any], info: Dict[str, Any], **kwargs: Any) -> str:
    """`kwargs`: priority, dedupe_key, subject (what the job is about: concept:1, lemma:2, catalog:3)."""
    return await asyncio.to_thread(
        jobs.enqueue, kind, {"args": args, "info": info}, queue=USER_QUEUE, **kwargs
    )


# The status values the app knows: lfd-jobs "running" is "processing" here, "cancelled" is "failed".
_APP_STATUS = {"running": "processing", "cancelled": "failed"}


def status_from_job(job: Job) -> Dict[str, Any]:
    """The status JSON the app polls (lemma, lemma-audio and card-setup status endpoints)."""
    info = dict((job.payload or {}).get("info") or {})
    iso = lambda d: d.isoformat() if d else None  # noqa: E731
    return {
        "job_id": job.id,
        "status": _APP_STATUS.get(job.status, job.status),
        **info,
        "created_at": iso(job.created_at),
        "started_at": iso(job.started_at),
        "completed_at": iso(job.finished_at),
        "result": job.result,
        "error": job.error,
    }


async def enqueue_lemma_job(
    term: str,
    target_language: str,
    description: Optional[str] = None,
    attribution: Optional[str] = None,
    concept_id: Optional[int] = None,
    user_id: Optional[int] = None,
) -> str:
    """Enqueue a lemma generation job; returns its job_id. ``user_id``: who asked (their LLM
    spend cap applies)."""
    job_id = await _enqueue(
        "lemma",
        {"term": term, "target_language": target_language, "description": description,
         "attribution": attribution, "concept_id": concept_id, "user_id": user_id},
        {"term": term, "target_language": target_language},
        priority=PRIORITY_INTERACTIVE,
        subject=f"concept:{concept_id}" if concept_id is not None else None,
    )
    logger.info("Enqueued lemma job %s", job_id)
    return job_id


async def enqueue_grammar_breakdown_job(
    *,
    concept_id: int,
    lemma_id: int,
    explanation_language_code: str,
) -> str:
    job_id = await _enqueue(
        "grammar_breakdown",
        {"concept_id": concept_id, "lemma_id": lemma_id, "explanation_language_code": explanation_language_code},
        {"job_type": "grammar_breakdown", "concept_id": concept_id, "lemma_id": lemma_id,
         "explanation_language_code": explanation_language_code},
        priority=PRIORITY_INTERACTIVE,
        # Two lemma jobs of one card can finish at once; both then ask for the same breakdown.
        dedupe_key=f"grammar_breakdown:{int(lemma_id)}:{explanation_language_code}",
        subject=f"concept:{concept_id}",
    )
    logger.info("Enqueued grammar breakdown job %s concept_id=%s lemma_id=%s", job_id, concept_id, lemma_id)
    return job_id


async def enqueue_image_job(
    concept_id: int,
    term: Optional[str] = None,
    description: Optional[str] = None,
    topic_id: Optional[int] = None,
    topic_description: Optional[str] = None,
) -> str:
    job_id = await _enqueue(
        "image",
        {"concept_id": concept_id, "term": term, "description": description, "topic_id": topic_id,
         "topic_description": topic_description},
        {"job_type": "image", "concept_id": concept_id},
        priority=PRIORITY_INTERACTIVE,
        subject=f"concept:{concept_id}",
    )
    logger.info("Enqueued image job %s", job_id)
    return job_id


async def enqueue_lemma_audio_job(
    lemma_id: int,
    term_override: Optional[str] = None,
    force: bool = False,
    text: Optional[str] = None,
) -> str:
    """Enqueue the clip of ``text`` of a lemma (None: its canonical spoken text); one active
    job per lemma and text unless ``force``."""
    from app.services.lemma_service.audio_clips import text_key

    job_id = await _enqueue(
        "lemma_audio",
        {"lemma_id": lemma_id, "term_override": term_override, "force": force, "text": text},
        {"job_type": "lemma_audio", "lemma_id": lemma_id},
        priority=PRIORITY_INTERACTIVE,
        dedupe_key=None if force else f"lemma_audio:{int(lemma_id)}" + (f":{text_key(text)}" if text else ""),
        subject=f"lemma:{lemma_id}",
    )
    logger.info("Enqueued lemma audio job %s lemma_id=%s", job_id, lemma_id)
    return job_id


async def enqueue_grammar_practice_quiz_job(catalog_id: int, model: Optional[str] = None) -> str:
    """Enqueue a practice-only quiz top-up of ``model``'s question set (None: the set a "newest"
    user sees); one active job per catalog and set (returns that one)."""
    job_id = await _enqueue(
        "grammar_practice_quiz",
        {"catalog_id": catalog_id, "model": model},
        {"job_type": "grammar_practice_quiz", "catalog_id": catalog_id},
        priority=PRIORITY_BACKGROUND,
        dedupe_key=f"grammar_practice_quiz:{int(catalog_id)}" + (f":{model}" if model else ""),
        subject=f"catalog:{catalog_id}",
    )
    logger.info("Enqueued grammar practice quiz job %s catalog_id=%s model=%s", job_id, catalog_id, model)
    return job_id


async def get_job_status(job_id: str) -> Optional[Dict[str, Any]]:
    job = await asyncio.to_thread(jobs.get, job_id)
    return status_from_job(job) if job else None


async def get_batch_status(job_ids: List[str]) -> List[Dict[str, Any]]:
    """Status per job id, in the same order; unknown ids get status "not_found"."""
    found = await asyncio.to_thread(jobs.get_many, job_ids)
    return [
        status_from_job(found[jid]) if jid in found else {"job_id": jid, "status": "not_found"}
        for jid in job_ids
    ]
