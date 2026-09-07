"""
Unified job queue: Redis/ARQ when REDIS_URL is set, in-process lemma queue otherwise.
Heavy jobs (lemma generation, image generation) are enqueued here; worker consumes from Redis.
"""
import json
import uuid
import logging
from datetime import datetime
from typing import Any, Dict, List, Optional

from app.core.config import settings
from app.services.job_queue.status_contract import (
    JOB_STATUS_TTL,
    decode_job_status,
    job_status_key,
    make_pending_grammar_breakdown_status,
    make_pending_image_status,
    make_pending_lemma_audio_status,
    make_pending_lemma_status,
    make_pending_grammar_practice_quiz_status,
)

logger = logging.getLogger(__name__)
async def enqueue_lemma_job(
    redis: Any,
    term: str,
    target_language: str,
    description: Optional[str] = None,
    attribution: Optional[str] = None,
    concept_id: Optional[int] = None,
) -> str:
    """
    Enqueue a lemma generation job. Uses Redis/ARQ if redis is set, else in-process queue.
    Returns job_id.
    """
    if redis is not None:
        job_id = str(uuid.uuid4())
        now = datetime.utcnow()
        status_data = make_pending_lemma_status(
            job_id=job_id, term=term, target_language=target_language, created_at=now
        )
        key = job_status_key(job_id)
        await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
        await redis.enqueue_job(
            "lemma_task",
            job_id,
            term,
            target_language,
            description,
            attribution,
            concept_id,
        )
        logger.info(f"Enqueued lemma job {job_id} to Redis")
        return job_id
    from app.services.lemma_service.generation_queue import get_lemma_queue
    queue = get_lemma_queue()
    return await queue.enqueue(
        term=term,
        target_language=target_language,
        description=description,
        attribution=attribution,
        concept_id=concept_id,
    )


async def enqueue_grammar_breakdown_job(
    redis: Any,
    *,
    concept_id: int,
    lemma_id: int,
    explanation_language_code: str,
) -> Optional[str]:
    """
    Enqueue a grammar breakdown job. Only works when redis is set; returns None otherwise.
    """
    if redis is None:
        return None
    job_id = str(uuid.uuid4())
    now = datetime.utcnow()
    status_data = make_pending_grammar_breakdown_status(
        job_id=job_id,
        concept_id=concept_id,
        lemma_id=lemma_id,
        explanation_language_code=explanation_language_code,
        created_at=now,
    )
    key = job_status_key(job_id)
    await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
    await redis.enqueue_job(
        "grammar_breakdown_task",
        job_id,
        concept_id,
        lemma_id,
        explanation_language_code,
    )
    logger.info(
        "Enqueued grammar breakdown job %s concept_id=%s lemma_id=%s",
        job_id,
        concept_id,
        lemma_id,
    )
    return job_id


async def enqueue_image_job(
    redis: Any,
    concept_id: int,
    term: Optional[str] = None,
    description: Optional[str] = None,
    topic_id: Optional[int] = None,
    topic_description: Optional[str] = None,
) -> Optional[str]:
    """
    Enqueue an image generation job. Only works when redis is set; returns None otherwise.
    """
    if redis is None:
        return None
    job_id = str(uuid.uuid4())
    now = datetime.utcnow()
    status_data = make_pending_image_status(
        job_id=job_id, concept_id=concept_id, created_at=now
    )
    key = job_status_key(job_id)
    await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
    await redis.enqueue_job(
        "image_task",
        job_id,
        concept_id,
        term,
        description,
        topic_id,
        topic_description,
    )
    logger.info(f"Enqueued image job {job_id} to Redis")
    return job_id


async def enqueue_lemma_audio_job(
    redis: Any,
    lemma_id: int,
    term_override: Optional[str] = None,
    force: bool = False,
) -> Optional[str]:
    """Enqueue lemma TTS. Returns job_id, or None when Redis is unset (caller should run sync)."""
    if redis is None:
        return None
    job_id = str(uuid.uuid4())
    now = datetime.utcnow()
    status_data = make_pending_lemma_audio_status(
        job_id=job_id, lemma_id=lemma_id, created_at=now
    )
    key = job_status_key(job_id)
    await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
    await redis.enqueue_job(
        "lemma_audio_task",
        job_id,
        lemma_id,
        term_override,
        force,
    )
    logger.info("Enqueued lemma audio job %s lemma_id=%s", job_id, lemma_id)
    return job_id


async def enqueue_grammar_practice_quiz_job(
    redis: Any,
    catalog_id: int,
) -> Optional[str]:
    """Enqueue a practice-only quiz top-up. Dedupes in-flight jobs per catalog.

    Returns the job_id when Redis handled it (new or already running).
    Returns None when Redis is unset so the caller can run a background task.
    """
    from app.services.grammar_catalog_service.practice_quiz import (
        PRACTICE_GENERATION_LOCK_TTL_SECONDS,
        practice_generation_job_id,
        practice_generation_lock_key,
        try_acquire_in_process_generation_lock,
    )

    job_id = practice_generation_job_id(catalog_id)
    if redis is None:
        if try_acquire_in_process_generation_lock(catalog_id):
            return None
        return job_id
    lock_key = practice_generation_lock_key(catalog_id)
    acquired = await redis.set(
        lock_key,
        job_id,
        nx=True,
        ex=PRACTICE_GENERATION_LOCK_TTL_SECONDS,
    )
    if not acquired:
        return job_id
    now = datetime.utcnow()
    status_data = make_pending_grammar_practice_quiz_status(
        job_id=job_id,
        catalog_id=catalog_id,
        created_at=now,
    )
    key = job_status_key(job_id)
    await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
    try:
        queued = await redis.enqueue_job(
            "grammar_practice_quiz_task",
            job_id,
            catalog_id,
            _job_id=job_id,
        )
        if queued is None:
            await redis.delete(f"arq:result:{job_id}")
            queued = await redis.enqueue_job(
                "grammar_practice_quiz_task",
                job_id,
                catalog_id,
                _job_id=job_id,
            )
        if queued is None:
            await redis.delete(lock_key)
            logger.warning(
                "Could not enqueue grammar practice quiz catalog_id=%s",
                catalog_id,
            )
            return job_id
    except Exception:
        await redis.delete(lock_key)
        raise
    logger.info(
        "Enqueued grammar practice quiz job %s catalog_id=%s",
        job_id,
        catalog_id,
    )
    return job_id


async def get_job_status(redis: Any, job_id: str) -> Optional[Dict[str, Any]]:
    """Get job status. Reads from Redis if redis is set, else from in-process lemma queue."""
    if redis is not None:
        key = job_status_key(job_id)
        raw = await redis.get(key)
        return decode_job_status(raw)
    from app.services.lemma_service.generation_queue import get_lemma_queue
    queue = get_lemma_queue()
    return queue.get_job_status(job_id)


async def get_batch_status(redis: Any, job_ids: List[str]) -> List[Dict[str, Any]]:
    """Get status for multiple jobs. Same order as job_ids; missing jobs have status null in dict."""
    if redis is not None:
        out = []
        for jid in job_ids:
            st = await get_job_status(redis, jid)
            if st is not None:
                out.append(st)
            else:
                out.append({"job_id": jid, "status": "not_found"})
        return out
    from app.services.lemma_service.generation_queue import get_lemma_queue
    queue = get_lemma_queue()
    out = []
    for jid in job_ids:
        st = queue.get_job_status(jid)
        if st is not None:
            out.append(st)
        else:
            out.append({"job_id": jid, "status": "not_found"})
    return out
