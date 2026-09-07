"""
Background task queue for lemma generation.
Allows non-blocking lemma generation with job status tracking.
"""
import asyncio
import uuid
from datetime import datetime, timedelta
from typing import Dict, Optional, Any
from enum import Enum
import logging
from sqlalchemy import func
from sqlmodel import Session, select
from app.core.database import engine
from app.models.models import Concept, Language, Lemma, User
from app.services.concept_service import log_concept_creation_for_quota

from app.services.llm_service import (
    call_gemini_api,
    LEMMA_GENERATION_HTTP_TIMEOUT_SECONDS,
    LEMMA_GENERATION_MAX_OUTPUT_TOKENS,
)
from app.services.lemma_service.generation_context import load_lemma_generation_context
from app.services.prompt_service import build_lemma_user_prompt
from app.services.lemma_service.service import (
    validate_llm_lemma_data,
    create_or_update_lemma_from_llm_data,
    validate_language_codes,
)
from app.services.lemma_service.script import (
    build_script_prompt_metadata,
    validate_and_collect_script_texts,
)

logger = logging.getLogger(__name__)

# asyncio.wait_for ceiling for one lemma generation: must exceed worst-case call_gemini_api
# wall time (HTTP uses LEMMA_GENERATION_HTTP_TIMEOUT_SECONDS per attempt; JSON-parse retries).
LEMMA_GENERATION_TIMEOUT_SECONDS = 420


class JobStatus(str, Enum):
    PENDING = "pending"
    PROCESSING = "processing"
    COMPLETED = "completed"
    FAILED = "failed"


async def run_lemma_generation(
    term: str,
    target_language: str,
    description: Optional[str] = None,
    attribution: Optional[str] = None,
    concept_id: Optional[int] = None,
) -> tuple[Optional[Dict[str, Any]], Optional[str]]:
    """
    Run lemma generation (used by in-process queue and by ARQ worker).
    Returns (result_dict, error_str); if error_str is not None, generation failed.
    """
    target_language_code = target_language.lower()
    with Session(engine) as session:
        generation_context = load_lemma_generation_context(
            session,
            concept_id=concept_id,
            term=term,
            description=description,
            attribution=attribution,
        )
    try:
        has_gender = False
        has_multiple_articles = False
        with Session(engine) as session:
            languages = validate_language_codes(session, [target_language_code])
            language = languages[0]
            has_gender = language.has_gender
            has_multiple_articles = language.has_multiple_articles
            script_prompt_metadata = build_script_prompt_metadata(session, target_language_code)
        # Always call LLM and overwrite; same behaviour for missing or existing lemma (replace_existing=True below)
        user_prompt = build_lemma_user_prompt(
            generation_context,
            target_language_code,
            scripts=script_prompt_metadata,
            has_gender=has_gender,
            has_multiple_articles=has_multiple_articles,
        )

        loop = asyncio.get_event_loop()
        try:
            llm_data, token_usage = await asyncio.wait_for(
                loop.run_in_executor(
                    None,
                    lambda: call_gemini_api(
                        prompt=user_prompt,
                        system_instruction=None,
                        max_output_tokens=LEMMA_GENERATION_MAX_OUTPUT_TOKENS,
                        timeout_seconds=LEMMA_GENERATION_HTTP_TIMEOUT_SECONDS,
                        response_mime_type_json=True,
                    ),
                ),
                timeout=LEMMA_GENERATION_TIMEOUT_SECONDS,
            )
        except asyncio.TimeoutError:
            raise Exception(
                f"Lemma generation timed out: Gemini did not respond within {LEMMA_GENERATION_TIMEOUT_SECONDS} seconds"
            ) from None

        llm_data = validate_llm_lemma_data(
            llm_data,
            target_language_code,
            has_gender=has_gender,
            has_multiple_articles=has_multiple_articles,
            expected_entry_kind=generation_context.entry_kind,
        )
        with Session(engine) as session:
            script_texts, default_script_code = validate_and_collect_script_texts(
                session=session,
                language_code=target_language_code,
                llm_data=llm_data,
            )
        from app.services.card_setup_service import is_card_setup_active

        schedule_gb_prefill = not is_card_setup_active(concept_id)
        charge_quota_on_success = False
        quota_user_id: int | None = None
        if concept_id is not None:
            with Session(engine) as session:
                lemma_count = session.exec(
                    select(func.count(Lemma.id)).where(Lemma.concept_id == concept_id)
                ).one()
                if (lemma_count or 0) > 0:
                    concept = session.get(Concept, concept_id)
                    if concept and concept.user_id is not None:
                        owner = session.get(User, concept.user_id)
                        if owner and not getattr(owner, "is_admin", False):
                            charge_quota_on_success = True
                            quota_user_id = concept.user_id
        lemma = None
        if concept_id is not None:
            with Session(engine) as session:
                lemma = create_or_update_lemma_from_llm_data(
                    session=session,
                    concept_id=concept_id,
                    language_code=target_language_code,
                    llm_data=llm_data,
                    replace_existing=True,
                    schedule_grammar_breakdown_prefill_enabled=schedule_gb_prefill,
                )
        # Audio is generated by the web process (GET /lemma-audio/{id} or POST generate)
        # so it writes to the volume; the worker often has no access to the same volume on Railway.
        if charge_quota_on_success and quota_user_id is not None:
            try:
                with Session(engine) as session:
                    log_concept_creation_for_quota(session, quota_user_id)
                    session.commit()
            except Exception as quota_err:
                logger.exception(
                    "Failed to log daily generation quota after lemma regen concept_id=%s: %s",
                    concept_id,
                    quota_err,
                )
        result = {
            'id': lemma.id if lemma is not None else None,
            'term': script_texts.get(default_script_code),
            'ipa': llm_data.get('ipa'),
            'description': llm_data.get('description'),
            'entry_kind': llm_data.get('entry_kind'),
            'lemma_word': llm_data.get('lemma_word'),
            'token_usage': {
                'prompt_tokens': token_usage.get('prompt_tokens', 0),
                'output_tokens': token_usage.get('output_tokens', 0),
                'total_tokens': token_usage.get('total_tokens', 0),
                'cached_content_token_count': token_usage.get('cached_content_token_count', 0),
                'thoughts_token_count': token_usage.get('thoughts_token_count', 0),
                'cost_usd': token_usage.get('cost_usd', 0.0),
                'cost_breakdown_usd': token_usage.get('cost_breakdown_usd'),
                'model_name': token_usage.get('model_name', 'unknown'),
            }
        }
        return (result, None)
    except Exception as e:
        logger.error(f"run_lemma_generation failed: {e}", exc_info=True)
        return (None, str(e))


class LemmaGenerationJob:
    """Represents a lemma generation job."""
    def __init__(
        self,
        job_id: str,
        term: str,
        target_language: str,
        description: Optional[str] = None,
        attribution: Optional[str] = None,
        concept_id: Optional[int] = None,
    ):
        self.job_id = job_id
        self.term = term
        self.target_language = target_language
        self.description = description
        self.attribution = attribution
        self.concept_id = concept_id
        self.status = JobStatus.PENDING
        self.created_at = datetime.utcnow()
        self.started_at: Optional[datetime] = None
        self.completed_at: Optional[datetime] = None
        self.result: Optional[Dict[str, Any]] = None
        self.error: Optional[str] = None


class LemmaGenerationQueue:
    """Manages a queue of lemma generation tasks."""
    
    def __init__(self, max_workers: int = 3):
        self.queue: asyncio.Queue = asyncio.Queue()
        self.jobs: Dict[str, LemmaGenerationJob] = {}
        self.max_workers = max_workers
        self.workers: list = []
        self._running = False
        self._cleanup_task: Optional[asyncio.Task] = None
        
    def start(self):
        """Start the background workers."""
        if self._running:
            return
        self._running = True
        for i in range(self.max_workers):
            worker = asyncio.create_task(self._worker(f"worker-{i}"))
            self.workers.append(worker)
        # Start cleanup task
        self._cleanup_task = asyncio.create_task(self._cleanup_old_jobs())
        logger.info(f"Started {self.max_workers} lemma generation workers")
    
    def stop(self):
        """Stop the background workers."""
        self._running = False
        for worker in self.workers:
            worker.cancel()
        self.workers.clear()
        if self._cleanup_task:
            self._cleanup_task.cancel()
        logger.info("Stopped lemma generation workers")
    
    async def _cleanup_old_jobs(self):
        """Periodically clean up old completed/failed jobs."""
        while self._running:
            try:
                await asyncio.sleep(3600)  # Run every hour
                cutoff_time = datetime.utcnow() - timedelta(hours=1)
                jobs_to_remove = [
                    job_id for job_id, job in self.jobs.items()
                    if (job.status in (JobStatus.COMPLETED, JobStatus.FAILED) 
                        and job.completed_at 
                        and job.completed_at < cutoff_time)
                ]
                for job_id in jobs_to_remove:
                    del self.jobs[job_id]
                if jobs_to_remove:
                    logger.info(f"Cleaned up {len(jobs_to_remove)} old jobs")
            except asyncio.CancelledError:
                break
            except Exception as e:
                logger.error(f"Error in cleanup task: {str(e)}")
    
    async def _worker(self, worker_name: str):
        """Background worker that processes jobs from the queue."""
        logger.info(f"{worker_name} started")
        while self._running:
            try:
                job = await asyncio.wait_for(self.queue.get(), timeout=1.0)
                logger.info(f"{worker_name} processing job {job.job_id}")
                await self._process_job(job)
                self.queue.task_done()
            except asyncio.TimeoutError:
                continue
            except asyncio.CancelledError:
                logger.info(f"{worker_name} cancelled")
                break
            except Exception as e:
                logger.error(f"{worker_name} error: {str(e)}", exc_info=True)
    
    async def _process_job(self, job: LemmaGenerationJob):
        """Process a single lemma generation job."""
        job.status = JobStatus.PROCESSING
        job.started_at = datetime.utcnow()
        try:
            result, error = await run_lemma_generation(
                term=job.term,
                target_language=job.target_language,
                description=job.description,
                attribution=job.attribution,
                concept_id=job.concept_id,
            )
            if error:
                job.status = JobStatus.FAILED
                job.error = error
                job.completed_at = datetime.utcnow()
                logger.error(f"Job {job.job_id} failed: {error}", exc_info=True)
            else:
                job.result = result
                job.status = JobStatus.COMPLETED
                job.completed_at = datetime.utcnow()
                logger.info(f"Job {job.job_id} completed successfully")
                if job.concept_id is not None:
                    try:
                        from sqlmodel import Session
                        from app.core.database import engine
                        from app.services.notification_service.push import send_card_ready_push
                        with Session(engine) as session:
                            send_card_ready_push(session, job.concept_id, job.term)
                    except Exception as push_err:
                        logger.warning("Push after lemma completion failed: %s", push_err)
            if job.concept_id is not None:
                try:
                    from app.services.card_setup_service import on_lemma_job_finished

                    await on_lemma_job_finished(None, job.concept_id, job.job_id)
                except Exception as setup_err:
                    logger.warning(
                        "Card setup after in-process lemma job failed concept_id=%s: %s",
                        job.concept_id,
                        setup_err,
                        exc_info=True,
                    )
        except Exception as e:
            job.status = JobStatus.FAILED
            job.error = str(e)
            job.completed_at = datetime.utcnow()
            logger.error(f"Job {job.job_id} failed: {str(e)}", exc_info=True)
    
    async def enqueue(
        self,
        term: str,
        target_language: str,
        description: Optional[str] = None,
        attribution: Optional[str] = None,
        concept_id: Optional[int] = None,
    ) -> str:
        """Enqueue a lemma generation job and return the job ID."""
        job_id = str(uuid.uuid4())
        job = LemmaGenerationJob(
            job_id=job_id,
            term=term,
            target_language=target_language,
            description=description,
            attribution=attribution,
            concept_id=concept_id,
        )
        
        self.jobs[job_id] = job
        await self.queue.put(job)
        logger.info(f"Enqueued job {job_id} for term '{term}', language {target_language}")
        return job_id
    
    def get_job(self, job_id: str) -> Optional[LemmaGenerationJob]:
        """Get a job by ID."""
        return self.jobs.get(job_id)
    
    def get_job_status(self, job_id: str) -> Optional[Dict[str, Any]]:
        """Get job status as a dictionary."""
        job = self.get_job(job_id)
        if not job:
            return None
        
        return {
            'job_id': job.job_id,
            'status': job.status.value,
            'term': job.term,
            'target_language': job.target_language,
            'created_at': job.created_at.isoformat(),
            'started_at': job.started_at.isoformat() if job.started_at else None,
            'completed_at': job.completed_at.isoformat() if job.completed_at else None,
            'result': job.result,
            'error': job.error,
        }


# Global queue instance
_lemma_queue: Optional[LemmaGenerationQueue] = None


def get_lemma_queue() -> LemmaGenerationQueue:
    """Get or create the global lemma generation queue."""
    global _lemma_queue
    if _lemma_queue is None:
        _lemma_queue = LemmaGenerationQueue(max_workers=3)
        _lemma_queue.start()
    return _lemma_queue


def stop_lemma_queue():
    """Stop the global lemma generation queue."""
    global _lemma_queue
    if _lemma_queue:
        _lemma_queue.stop()
        _lemma_queue = None

