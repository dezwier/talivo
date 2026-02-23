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

logger = logging.getLogger(__name__)

# Redis key prefix and TTL for job status (24h)
JOB_STATUS_PREFIX = "job_status:"
JOB_STATUS_TTL = 86400


def _make_lemma_status(
    job_id: str,
    status: str,
    term: str,
    target_language: str,
    created_at: datetime,
    started_at: Optional[datetime] = None,
    completed_at: Optional[datetime] = None,
    result: Optional[Dict[str, Any]] = None,
    error: Optional[str] = None,
) -> Dict[str, Any]:
    return {
        "job_id": job_id,
        "status": status,
        "term": term,
        "target_language": target_language,
        "created_at": created_at.isoformat() if isinstance(created_at, datetime) else created_at,
        "started_at": started_at.isoformat() if started_at else None,
        "completed_at": completed_at.isoformat() if completed_at else None,
        "result": result,
        "error": error,
    }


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
        status_data = _make_lemma_status(
            job_id=job_id,
            status="pending",
            term=term,
            target_language=target_language,
            created_at=now,
        )
        key = f"{JOB_STATUS_PREFIX}{job_id}"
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
    from app.services.lemma_generation_queue import get_lemma_queue
    queue = get_lemma_queue()
    return await queue.enqueue(
        term=term,
        target_language=target_language,
        description=description,
        attribution=attribution,
        concept_id=concept_id,
    )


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
    status_data = {
        "job_id": job_id,
        "status": "pending",
        "job_type": "image",
        "concept_id": concept_id,
        "created_at": now.isoformat(),
        "started_at": None,
        "completed_at": None,
        "result": None,
        "error": None,
    }
    key = f"{JOB_STATUS_PREFIX}{job_id}"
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


async def get_job_status(redis: Any, job_id: str) -> Optional[Dict[str, Any]]:
    """Get job status. Reads from Redis if redis is set, else from in-process lemma queue."""
    if redis is not None:
        key = f"{JOB_STATUS_PREFIX}{job_id}"
        raw = await redis.get(key)
        if raw is None:
            return None
        if isinstance(raw, bytes):
            raw = raw.decode("utf-8")
        return json.loads(raw)
    from app.services.lemma_generation_queue import get_lemma_queue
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
    from app.services.lemma_generation_queue import get_lemma_queue
    queue = get_lemma_queue()
    out = []
    for jid in job_ids:
        st = queue.get_job_status(jid)
        if st is not None:
            out.append(st)
        else:
            out.append({"job_id": jid, "status": "not_found"})
    return out
