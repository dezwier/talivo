"""
Worker services for heavy jobs on the shared lfd-jobs queue (`lfd_jobs` table, app/core/jobs.py).

    python -m app.worker                  # learners: lemma, image, grammar breakdown, audio,
                                          # flashcard exports (PDF print)
    python -m app.worker --queue admin    # admin prefill runs from the Cards tab, one at a time

Each handler gets the job and returns its result. Jobs that feed card setup record their outcome
first and then move the setup on (card_setup_service reads the job's status); recording it again
afterwards is a no-op, as the job is no longer running.
"""
from __future__ import annotations

import argparse
import asyncio
import logging
from typing import Any

import lfd_errors
from lfd_jobs import Sweep
from lfd_jobs.queue import Job, JobFailed, run_queue_worker
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.core.jobs import ADMIN_QUEUE, USER_QUEUE, admin_jobs, admin_worker_stopping, jobs

logger = logging.getLogger("app.worker")


def run_lemma(job: Job) -> Any:
    from app.services.card_setup_service import on_lemma_job_finished
    from app.services.lemma_service.generation_queue import run_lemma_generation

    a = job.payload["args"]
    result, error = asyncio.run(run_lemma_generation(
        term=a["term"], target_language=a["target_language"], description=a.get("description"),
        attribution=a.get("attribution"), concept_id=a.get("concept_id"), user_id=a.get("user_id"),
    ))
    if error:
        jobs.fail(job, error, retry=False)
    else:
        jobs.complete(job, result)
    if a.get("concept_id") is not None:
        try:
            asyncio.run(on_lemma_job_finished(a["concept_id"], job.id))
        except Exception:
            logger.warning("Card setup after lemma job failed concept_id=%s", a["concept_id"], exc_info=True)
    if error:
        raise JobFailed(error)
    return result


def run_image(job: Job) -> Any:
    from app.schemas.concept import GenerateImageRequest
    from app.services.ai_model_service import current_model, model_order
    from app.services.image_service.service import generate_concept_image_logic, get_concept_image_url

    a = job.payload["args"]
    request = GenerateImageRequest(
        concept_id=a["concept_id"], term=a.get("term"), description=a.get("description"),
        topic_id=a.get("topic_id"), topic_description=a.get("topic_description"),
    )
    with Session(engine) as session:
        image_path = generate_concept_image_logic(session=session, request=request)
        session.commit()
    # The version just made (the current image model's); other models' versions stay.
    image_url = (
        get_concept_image_url(a["concept_id"], order=model_order("image", current_model("image")))
        if image_path else None
    )
    return {"image_url": image_url, "concept_id": a["concept_id"]}


def run_grammar_breakdown(job: Job) -> Any:
    from app.services.card_setup_service import on_grammar_breakdown_job_finished
    from app.services.grammar_breakdown_service.service import get_or_create_breakdown

    a = job.payload["args"]
    try:
        with Session(engine) as session:
            get_or_create_breakdown(
                session=session, lemma_id=a["lemma_id"], explanation_language_code=a["explanation_language_code"],
            )
            session.commit()
    except Exception as e:
        logger.exception("grammar breakdown job %s failed", job.id)
        jobs.fail(job, str(e), retry=False)
        asyncio.run(on_grammar_breakdown_job_finished(a["concept_id"], succeeded=False))
        raise JobFailed(str(e)) from e
    result = {"lemma_id": a["lemma_id"], "concept_id": a["concept_id"]}
    jobs.complete(job, result)
    asyncio.run(on_grammar_breakdown_job_finished(a["concept_id"], succeeded=True))
    return result


def run_lemma_audio(job: Job) -> Any:
    from app.services.audio_service import generate_and_store_lemma_audio_by_id
    from app.services.lemma_service.audio_clips import clip_url, get_clip, spoken_texts

    a = job.payload["args"]
    lemma_id, text = a["lemma_id"], a.get("text")
    spoken = generate_and_store_lemma_audio_by_id(lemma_id, a.get("term_override"), text)
    with Session(engine) as session:
        clip = get_clip(session, lemma_id, text or spoken_texts(session, [lemma_id]).get(lemma_id))
        url = clip_url(clip) if clip is not None else None
    return {"lemma_id": lemma_id, "audio_url": url, "tts_input_text": spoken}


# Kinds this API no longer makes. A job of one still queued (from before its removal) is failed
# with a log line, so it does not wait in the queue for ever.
REMOVED_KINDS = ("grammar_practice_quiz",)  # the old Course's practice-quiz top-ups


def run_removed(job: Job) -> Any:
    logger.info("Job %s of the removed kind %r skipped", job.id, job.kind)
    raise JobFailed(f"job kind {job.kind!r} no longer exists", code="REMOVED")


def run_flashcard_export(job: Job) -> Any:
    from app.services.flashcard_export_service.worker import run_flashcard_export as run

    return run(job)


def sweep_flashcard_exports() -> int:
    from app.services.flashcard_export_service.worker import sweep_flashcard_exports as sweep

    return sweep()


def run_admin_prefill(job: Job) -> Any:
    from app.services.admin_cron_run_service.service import execute_admin_cron_run

    return execute_admin_cron_run(job)


USER_HANDLERS = {
    "lemma": run_lemma,
    "image": run_image,
    "grammar_breakdown": run_grammar_breakdown,
    "lemma_audio": run_lemma_audio,
    "flashcard_export": run_flashcard_export,
    **{kind: run_removed for kind in REMOVED_KINDS},
}
# A 1500-card export holds a browser and a ~150 MB PDF: two at a time across all workers.
USER_LIMITS = {"flashcard_export": 2}
ADMIN_HANDLERS = {"admin_prefill": run_admin_prefill}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Talivo background worker (lfd_jobs queue)")
    parser.add_argument("--queue", choices=[USER_QUEUE, ADMIN_QUEUE], default=USER_QUEUE)
    parser.add_argument("--threads", type=int, default=None, help="default: 8 for learners, 1 for admin")
    args = parser.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
    lfd_errors.init(settings.sentry_dsn, app=f"talivo-worker-{args.queue}")
    if args.queue == ADMIN_QUEUE:
        from app.services.admin_cron_run_service.service import job_log

        # One run at a time: prefill capture redirects the process's stdout.
        run_queue_worker(admin_jobs, ADMIN_HANDLERS, queues=[ADMIN_QUEUE], threads=1, name="admin-worker",
                         sweeps=[Sweep(3600, job_log.purge, "logs")], stop=admin_worker_stopping)
    else:
        run_queue_worker(jobs, USER_HANDLERS, queues=[USER_QUEUE], threads=args.threads or 8, name="user-worker",
                         limits=USER_LIMITS, sweeps=[Sweep(3600, sweep_flashcard_exports, "flashcard-exports")])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
