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
from sqlmodel import Session, select
from sqlalchemy import func
from app.core.database import engine

from app.services.llm_service import call_gemini_api
from app.services.prompt_service import (
    generate_lemma_system_instruction,
    generate_lemma_user_prompt
)
from app.services.lemma_service import (
    validate_llm_lemma_data,
    create_or_update_lemma_from_llm_data,
    validate_language_codes,
)
from app.models.models import Lemma

logger = logging.getLogger(__name__)


class JobStatus(str, Enum):
    PENDING = "pending"
    PROCESSING = "processing"
    COMPLETED = "completed"
    FAILED = "failed"


class LemmaGenerationJob:
    """Represents a lemma generation job."""
    def __init__(
        self,
        job_id: str,
        term: str,
        target_language: str,
        description: Optional[str] = None,
        part_of_speech: Optional[str] = None,
        concept_id: Optional[int] = None,
    ):
        self.job_id = job_id
        self.term = term
        self.target_language = target_language
        self.description = description
        self.part_of_speech = part_of_speech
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
            # Get a database session
            with Session(engine) as session:
                # Validate target language exists
                target_language_code = job.target_language.lower()
                validate_language_codes(session, [target_language_code])
                
                # Check if lemma already exists and is complete (only if concept_id provided)
                if job.concept_id is not None:
                    all_lemmas_for_concept_lang = session.exec(
                        select(Lemma).where(
                            Lemma.concept_id == job.concept_id,
                            func.lower(Lemma.language_code) == target_language_code.lower()
                        )
                    ).all()
                    
                    existing_lemma = all_lemmas_for_concept_lang[0] if all_lemmas_for_concept_lang else None
                    
                    if existing_lemma:
                        # Helper function to check if a field is missing
                        def is_missing(field_value):
                            return field_value is None or (isinstance(field_value, str) and not field_value.strip())
                        
                        term_missing = is_missing(existing_lemma.term)
                        ipa_missing = is_missing(existing_lemma.ipa)
                        description_missing = is_missing(existing_lemma.description)
                        
                        has_missing_data = term_missing or ipa_missing or description_missing
                        
                        if not has_missing_data:
                            # Lemma exists and is complete - skip generation
                            logger.info(f"Job {job.job_id}: Lemma already exists and is complete for concept {job.concept_id}, language {target_language_code}. Skipping generation.")
                            job.result = {
                                'term': existing_lemma.term,
                                'ipa': existing_lemma.ipa,
                                'description': existing_lemma.description,
                                'gender': existing_lemma.gender,
                                'article': existing_lemma.article,
                                'plural_form': existing_lemma.plural_form,
                                'verb_type': existing_lemma.verb_type,
                                'auxiliary_verb': existing_lemma.auxiliary_verb,
                                'register': existing_lemma.formality_register,
                                'token_usage': {
                                    'prompt_tokens': 0,
                                    'output_tokens': 0,
                                    'total_tokens': 0,
                                    'cost_usd': 0.0,
                                    'model_name': 'skipped'
                                }
                            }
                            job.status = JobStatus.COMPLETED
                            job.completed_at = datetime.utcnow()
                            logger.info(f"Job {job.job_id} completed (skipped - already exists)")
                            return
                
            # Release database session before LLM call to free up connection pool
            # Generate system instruction and user prompt (no DB needed)
            system_instruction = generate_lemma_system_instruction(
                term=job.term,
                description=job.description,
                part_of_speech=job.part_of_speech
            )
            
            user_prompt = generate_lemma_user_prompt(target_language=target_language_code)
            
            logger.info(f"Calling Gemini API for job {job.job_id}: term='{job.term}', target_language={target_language_code}")
            
            # Call Gemini API (this can take 5-10 seconds - session is released)
            llm_data, token_usage = call_gemini_api(
                prompt=user_prompt,
                system_instruction=system_instruction
            )
            
            logger.info(f"Gemini API call completed for job {job.job_id}. Tokens: {token_usage['total_tokens']}, Cost: ${token_usage['cost_usd']:.6f}")
            
            # Validate LLM output (no DB needed)
            validate_llm_lemma_data(llm_data, target_language_code)
            
            # Re-acquire database session only when needed for saving
            if job.concept_id is not None:
                with Session(engine) as session:
                    create_or_update_lemma_from_llm_data(
                        session=session,
                        concept_id=job.concept_id,
                        language_code=target_language_code,
                        llm_data=llm_data,
                        replace_existing=True
                    )
            
            # Build result
            job.result = {
                'term': llm_data.get('term'),
                'ipa': llm_data.get('ipa'),
                'description': llm_data.get('description'),
                'gender': llm_data.get('gender'),
                'article': llm_data.get('article'),
                'plural_form': llm_data.get('plural_form'),
                'verb_type': llm_data.get('verb_type'),
                'auxiliary_verb': llm_data.get('auxiliary_verb'),
                'register': llm_data.get('register'),
                'token_usage': {
                    'prompt_tokens': token_usage.get('prompt_tokens', 0),
                    'output_tokens': token_usage.get('output_tokens', 0),
                    'total_tokens': token_usage.get('total_tokens', 0),
                    'cost_usd': token_usage.get('cost_usd', 0.0),
                    'model_name': token_usage.get('model_name', 'unknown')
                }
            }
            
            job.status = JobStatus.COMPLETED
            job.completed_at = datetime.utcnow()
            logger.info(f"Job {job.job_id} completed successfully")
                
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
        part_of_speech: Optional[str] = None,
        concept_id: Optional[int] = None,
    ) -> str:
        """Enqueue a lemma generation job and return the job ID."""
        job_id = str(uuid.uuid4())
        job = LemmaGenerationJob(
            job_id=job_id,
            term=term,
            target_language=target_language,
            description=description,
            part_of_speech=part_of_speech,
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

