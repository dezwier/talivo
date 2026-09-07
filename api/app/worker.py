"""
ARQ worker for heavy jobs: lemma generation, image generation, admin cron prefills.
Run with: arq app.worker.WorkerSettings
Admin cron prefills: arq app.worker.AdminCronWorkerSettings
"""
import asyncio
import json
import logging
from datetime import datetime
from typing import Optional

from arq.connections import ArqRedis, RedisSettings

from app.core.config import settings
from app.core.database import engine
from app.core.firebase_bootstrap import configure_firebase_credentials_from_env
from app.services.lemma_service.generation_queue import run_lemma_generation
from app.services.image_service.service import generate_concept_image_logic, get_concept_image_url
from app.services.grammar_breakdown_service.service import get_or_create_breakdown
from app.services.audio_service import (
    generate_and_store_lemma_audio_by_id,
    get_lemma_audio_url,
)
from app.services.card_setup_service import on_grammar_breakdown_job_finished, on_lemma_job_finished
from app.services.job_queue.status_contract import (
    JOB_STATUS_TTL,
    coalesce_created_at,
    decode_job_status,
    job_status_key,
)
from app.schemas.concept import GenerateImageRequest
from sqlmodel import Session

logger = logging.getLogger(__name__)

# Ensure Firebase Admin credentials are configured in ARQ worker processes too.
configure_firebase_credentials_from_env()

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
    key = job_status_key(job_id)
    started_at = datetime.utcnow()
    try:
        # Update status to processing
        raw = await redis.get(key)
        previous_status = decode_job_status(raw)
        if previous_status:
            status_data = dict(previous_status)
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
        created_at_str = coalesce_created_at(previous_status, completed_at)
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
        if concept_id is not None:
            try:
                await on_lemma_job_finished(redis, concept_id, job_id)
            except Exception as setup_err:
                logger.warning(
                    "Card setup after lemma job failed concept_id=%s: %s",
                    concept_id,
                    setup_err,
                    exc_info=True,
                )
        # Send push notification if card creation push is enabled for concept owner
        if not error and concept_id is not None:
            try:
                from app.services.notification_service.push import send_card_ready_push
                with Session(engine) as session:
                    send_card_ready_push(session, concept_id, term)
            except Exception as push_err:
                logger.warning("Push after lemma completion failed: %s", push_err)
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
        if concept_id is not None:
            try:
                await on_lemma_job_finished(redis, concept_id, job_id)
            except Exception as setup_err:
                logger.warning(
                    "Card setup after failed lemma job concept_id=%s: %s",
                    concept_id,
                    setup_err,
                    exc_info=True,
                )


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
    key = job_status_key(job_id)
    started_at = datetime.utcnow()
    try:
        raw = await redis.get(key)
        previous_status = decode_job_status(raw)
        if previous_status:
            status_data = dict(previous_status)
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
            session.commit()
        completed_at = datetime.utcnow()
        image_url = get_concept_image_url(concept_id) if image_path else None
        created_at_str = coalesce_created_at(previous_status, completed_at)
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


async def grammar_breakdown_task(
    ctx: dict,
    job_id: str,
    concept_id: int,
    lemma_id: int,
    explanation_language_code: str,
) -> None:
    """ARQ task: generate and cache grammar breakdown for card setup."""
    redis: ArqRedis = ctx["redis"]
    key = job_status_key(job_id)
    started_at = datetime.utcnow()
    try:
        raw = await redis.get(key)
        previous_status = decode_job_status(raw)
        if previous_status:
            status_data = dict(previous_status)
            status_data["status"] = "processing"
            status_data["started_at"] = started_at.isoformat()
            await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
        with Session(engine) as session:
            get_or_create_breakdown(
                session=session,
                lemma_id=lemma_id,
                explanation_language_code=explanation_language_code,
            )
            session.commit()
        completed_at = datetime.utcnow()
        created_at_str = coalesce_created_at(previous_status, completed_at)
        status_data = {
            "job_id": job_id,
            "status": "completed",
            "job_type": "grammar_breakdown",
            "concept_id": concept_id,
            "lemma_id": lemma_id,
            "explanation_language_code": explanation_language_code,
            "created_at": created_at_str,
            "started_at": started_at.isoformat(),
            "completed_at": completed_at.isoformat(),
            "result": {"lemma_id": lemma_id, "concept_id": concept_id},
            "error": None,
        }
        await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
        await on_grammar_breakdown_job_finished(redis, concept_id, succeeded=True)
    except Exception as e:
        logger.exception("grammar_breakdown_task %s failed", job_id)
        completed_at = datetime.utcnow()
        status_data = {
            "job_id": job_id,
            "status": "failed",
            "job_type": "grammar_breakdown",
            "concept_id": concept_id,
            "lemma_id": lemma_id,
            "explanation_language_code": explanation_language_code,
            "created_at": datetime.utcnow().isoformat(),
            "started_at": started_at.isoformat(),
            "completed_at": completed_at.isoformat(),
            "result": None,
            "error": str(e),
        }
        await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
        await on_grammar_breakdown_job_finished(redis, concept_id, succeeded=False)


async def lemma_audio_task(
    ctx: dict,
    job_id: str,
    lemma_id: int,
    term_override: Optional[str],
    force: bool,
) -> None:
    """ARQ task: generate lemma TTS and update Redis job status."""
    redis: ArqRedis = ctx["redis"]
    key = job_status_key(job_id)
    started_at = datetime.utcnow()
    try:
        raw = await redis.get(key)
        previous_status = decode_job_status(raw)
        if previous_status:
            status_data = dict(previous_status)
            status_data["status"] = "processing"
            status_data["started_at"] = started_at.isoformat()
            await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
        spoken = await asyncio.to_thread(
            generate_and_store_lemma_audio_by_id, lemma_id, term_override
        )
        completed_at = datetime.utcnow()
        audio_url = get_lemma_audio_url(lemma_id)
        created_at_str = coalesce_created_at(previous_status, completed_at)
        status_data = {
            "job_id": job_id,
            "status": "completed",
            "job_type": "lemma_audio",
            "lemma_id": lemma_id,
            "created_at": created_at_str,
            "started_at": started_at.isoformat(),
            "completed_at": completed_at.isoformat(),
            "result": {
                "lemma_id": lemma_id,
                "audio_url": audio_url,
                "tts_input_text": spoken,
            },
            "error": None,
        }
        await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
    except Exception as e:
        logger.exception("lemma_audio_task %s failed", job_id)
        completed_at = datetime.utcnow()
        status_data = {
            "job_id": job_id,
            "status": "failed",
            "job_type": "lemma_audio",
            "lemma_id": lemma_id,
            "created_at": datetime.utcnow().isoformat(),
            "started_at": started_at.isoformat(),
            "completed_at": completed_at.isoformat(),
            "result": None,
            "error": str(e),
        }
        await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)


async def grammar_practice_quiz_task(
    ctx: dict,
    job_id: str,
    catalog_id: int,
) -> None:
    """ARQ task: generate practice-only questions and append them to the shared bank."""
    from app.services.grammar_catalog_service.practice_quiz import (
        generate_and_append_practice_questions,
        practice_generation_job_id,
        practice_generation_lock_key,
    )

    redis: ArqRedis = ctx["redis"]
    key = job_status_key(job_id)
    lock_key = practice_generation_lock_key(catalog_id)
    result_key = f"arq:result:{practice_generation_job_id(catalog_id)}"
    started_at = datetime.utcnow()
    try:
        raw = await redis.get(key)
        previous_status = decode_job_status(raw)
        if previous_status:
            status_data = dict(previous_status)
            status_data["status"] = "processing"
            status_data["started_at"] = started_at.isoformat()
            await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
        inserted = await asyncio.to_thread(
            generate_and_append_practice_questions, catalog_id
        )
        completed_at = datetime.utcnow()
        created_at_str = coalesce_created_at(previous_status, completed_at)
        status_data = {
            "job_id": job_id,
            "status": "completed",
            "job_type": "grammar_practice_quiz",
            "catalog_id": catalog_id,
            "created_at": created_at_str,
            "started_at": started_at.isoformat(),
            "completed_at": completed_at.isoformat(),
            "result": {"inserted": inserted},
            "error": None,
        }
        await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
    except Exception as e:
        logger.exception("grammar_practice_quiz_task %s failed", job_id)
        completed_at = datetime.utcnow()
        status_data = {
            "job_id": job_id,
            "status": "failed",
            "job_type": "grammar_practice_quiz",
            "catalog_id": catalog_id,
            "created_at": datetime.utcnow().isoformat(),
            "started_at": started_at.isoformat(),
            "completed_at": completed_at.isoformat(),
            "result": None,
            "error": str(e),
        }
        await redis.set(key, json.dumps(status_data), ex=JOB_STATUS_TTL)
    finally:
        await redis.delete(lock_key)
        # Allow a later top-up to reuse the catalog-scoped ARQ job id.
        await redis.delete(result_key)


async def admin_cron_prefill_task(ctx: dict, run_id: str) -> None:
    """ARQ task: execute an admin-triggered prefill run by run_id."""
    from app.services.admin_cron_run_service.service import execute_admin_cron_run

    await asyncio.to_thread(execute_admin_cron_run, run_id)


class WorkerSettings:
    """ARQ worker settings. Run with: arq app.worker.WorkerSettings"""
    redis_settings = RedisSettings.from_dsn(settings.redis_url or "redis://localhost:6379")
    functions = [lemma_task, image_task, grammar_breakdown_task, lemma_audio_task, grammar_practice_quiz_task]


class AdminCronWorkerSettings:
    """Dedicated worker for admin prefill jobs. Run with: arq app.worker.AdminCronWorkerSettings"""
    redis_settings = RedisSettings.from_dsn(settings.redis_url or "redis://localhost:6379")
    queue_name = "admin_cron"
    functions = [admin_cron_prefill_task]
    job_timeout = 86400
    # One job at a time: prefill capture uses process-global stdout redirection.
    max_jobs = 1
    health_check_interval = 30
