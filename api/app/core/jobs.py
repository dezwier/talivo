"""Background jobs on the shared lfd-jobs queue: one `lfd_jobs` table in Talivo's Postgres.

The API enqueues and returns a job id; the worker services run the jobs (`app/worker.py`):
- queue "default" (Railway "worker user"): lemma, image, grammar breakdown, lemma audio,
  practice quiz top-ups, for learners. Several threads, as the jobs mostly wait on OpenAI.
- queue "admin" (Railway "worker admin"): admin prefill runs from the Cards tab, one at a
  time (prefill capture redirects the process's stdout), with a lease as long as a run may take.

Learners poll the job's row (`app.services.job_queue.get_job_status`). See learnfromdata
shared/jobs/SPEC.md.
"""
from __future__ import annotations

from lfd_jobs.queue import JobQueue, jobs_table
from sqlmodel import SQLModel

from app.core.database import engine

# Registered on the app metadata so tests (init_db) create it; production: migration 179.
jobs_table(SQLModel.metadata)

USER_QUEUE = "default"
ADMIN_QUEUE = "admin"

# Lemma generation gives up after 420 s; a lease of 15 min covers every user job.
jobs = JobQueue(engine, lease_seconds=900, retry_delay_seconds=30)
# Admin prefills may run for hours (ARQ allowed a day).
admin_jobs = JobQueue(engine, lease_seconds=25 * 3600, retry_delay_seconds=60)
