"""
ARQ worker for heavy jobs: lemma generation, image generation.
Run with: arq app.worker.WorkerSettings
"""
import json
import logging
from datetime import datetime
from typing import Any, Optional

from arq.connections import ArqRedis, RedisSettings

from app.core.config import settings
from app.core.database import engine
from app.core.firebase_bootstrap import configure_firebase_credentials_from_env
from app.services.grammar_breakdown_card_prefill import schedule_grammar_breakdown_prefill
from app.services.lemma_generation_queue import run_lemma_generation
from app.services.image_service import generate_concept_image_logic, get_concept_image_url
from app.schemas.concept import GenerateImageRequest
from sqlmodel import Session

logger = logging.getLogger(__name__)

# Ensure Firebase Admin credentials are configured in ARQ worker processes too.
configure_firebase_credentials_from_env()

JOB_STATUS_PREFIX = "job_status:"
JOB_STATUS_TTL = 86400


async def lemma_task(
    ctx: dict,
    job_id: str,
    term: str,
    target_language: str,
    description: Optional[str],
    attribution: Optional[str],
    concept_id: Optional[int],
) -> None:
    """ARQ task: run lemma generation and update Redis job status."""
    redis: ArqRedis = ctx["redis"]
    key = f"{JOB_STATUS_PREFIX}{job_id}"
    started_at = datetime.utcnow()
    try:
        # Update status to processing
        raw = await redis.get(key)
        if raw:
            status_data = json.loads(raw.decode("utf-8") if isinstance(raw, bytes) else raw)
            status_data["status"] = "processing"
            status_data["started_at"] = started_at.isoformat()
            await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
        result, error = await run_lemma_generation(
            term=term,
            target_language=target_language,
            description=description,
            attribution=attribution,
            concept_id=concept_id,
        )
        completed_at = datetime.utcnow()
        created_at_str = completed_at.isoformat()
        if raw:
            prev = json.loads(raw.decode("utf-8") if isinstance(raw, bytes) else raw)
            created_at_str = prev.get("created_at", created_at_str)
        status_data = {
            "job_id": job_id,
            "status": "failed" if error else "completed",
            "term": term,
            "target_language": target_language,
            "created_at": created_at_str,
            "started_at": started_at.isoformat(),
            "completed_at": completed_at.isoformat(),
            "result": result,
            "error": error,
        }
        await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
        # Send push notification if card creation push is enabled for concept owner
        if not error and concept_id is not None:
            try:
                from app.services.push_service import send_card_ready_push
                with Session(engine) as session:
                    send_card_ready_push(session, concept_id, term)
            except Exception as push_err:
                logger.warning("Push after lemma completion failed: %s", push_err)
            lemma_id = result.get("id") if result else None
            if lemma_id is not None:
                schedule_grammar_breakdown_prefill(lemma_id)
    except Exception as e:
        logger.exception(f"lemma_task {job_id} failed")
        completed_at = datetime.utcnow()
        status_data = {
            "job_id": job_id,
            "status": "failed",
            "term": term,
            "target_language": target_language,
            "created_at": datetime.utcnow().isoformat(),
            "started_at": started_at.isoformat(),
            "completed_at": completed_at.isoformat(),
            "result": None,
            "error": str(e),
        }
        await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)


async def image_task(
    ctx: dict,
    job_id: str,
    concept_id: int,
    term: Optional[str],
    description: Optional[str],
    topic_id: Optional[int],
    topic_description: Optional[str],
) -> None:
    """ARQ task: run image generation and update Redis job status."""
    redis: ArqRedis = ctx["redis"]
    key = f"{JOB_STATUS_PREFIX}{job_id}"
    started_at = datetime.utcnow()
    try:
        raw = await redis.get(key)
        if raw:
            status_data = json.loads(raw.decode("utf-8") if isinstance(raw, bytes) else raw)
            status_data["status"] = "processing"
            status_data["started_at"] = started_at.isoformat()
            await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
        request = GenerateImageRequest(
            concept_id=concept_id,
            term=term,
            description=description,
            topic_id=topic_id,
            topic_description=topic_description,
        )
        with Session(engine) as session:
            image_path = generate_concept_image_logic(session=session, request=request)
        completed_at = datetime.utcnow()
        image_url = get_concept_image_url(concept_id) if image_path else None
        created_at_str = completed_at.isoformat()
        if raw:
            prev = json.loads(raw.decode("utf-8") if isinstance(raw, bytes) else raw)
            created_at_str = prev.get("created_at", created_at_str)
        status_data = {
            "job_id": job_id,
            "status": "completed",
            "job_type": "image",
            "concept_id": concept_id,
            "created_at": created_at_str,
            "started_at": started_at.isoformat(),
            "completed_at": completed_at.isoformat(),
            "result": {"image_url": image_url, "concept_id": concept_id},
            "error": None,
        }
        await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
    except Exception as e:
        logger.exception(f"image_task {job_id} failed")
        completed_at = datetime.utcnow()
        status_data = {
            "job_id": job_id,
            "status": "failed",
            "job_type": "image",
            "concept_id": concept_id,
            "created_at": datetime.utcnow().isoformat(),
            "started_at": started_at.isoformat(),
            "completed_at": completed_at.isoformat(),
            "result": None,
            "error": str(e),
        }
        await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)


class WorkerSettings:
    """ARQ worker settings. Run with: arq app.worker.WorkerSettings"""
    redis_settings = RedisSettings.from_dsn(settings.redis_url or "redis://localhost:6379")
    functions = [lemma_task, image_task]
