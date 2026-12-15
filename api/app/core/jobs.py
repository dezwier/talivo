"""Background jobs on the shared lfd-jobs queue: one `lfd_jobs` table in Talivo's Postgres.

The API enqueues and returns a job id; the worker services run the jobs (`app/worker.py`):
- queue "default" (Railway "worker"): lemma, image, grammar breakdown, lemma audio,
  practice quiz top-ups, for learners. Several threads, as the jobs mostly wait on OpenAI.
- queue "admin" (Railway "worker-admin"): admin prefill runs from the Cards tab, one at a
  time (prefill capture redirects the process's stdout). A run renews its lease with its
  progress after each item, so a run of hours keeps a 15 min lease. A deploy stops the run
  between items (`admin_worker_stopping`): it fails at once, "stopped by a deploy". When the
  container is killed mid-item instead, the lease runs out and the run fails within 15 min.

Learners poll the job's row (`app.services.job_queue.get_job_status`). See learnfromdata
shared/jobs/SPEC.md.
"""
from __future__ import annotations

import threading

from lfd_jobs.queue import JobQueue, jobs_table
from sqlmodel import SQLModel

from app.core.database import engine

# Registered on the app metadata so tests (init_db) create it; production: migration 179.
jobs_table(SQLModel.metadata)

USER_QUEUE = "default"
ADMIN_QUEUE = "admin"

# Lemma generation gives up after 420 s; a lease of 15 min covers every user job.
jobs = JobQueue(engine, lease_seconds=900, retry_delay_seconds=30)
# Admin prefills run for hours, renewing the lease with their progress after each item.
admin_jobs = JobQueue(engine, lease_seconds=900, retry_delay_seconds=60)
# Set when the admin worker is asked to stop (SIGTERM on a deploy): the run ends between items.
admin_worker_stopping = threading.Event()
