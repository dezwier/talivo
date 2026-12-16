# Railway: heavy jobs on workers

Heavy work (lemma, image, grammar breakdown and audio generation, flashcard exports, admin
prefills) never runs in an API request. The API adds a row to the `lfd_jobs` table and returns
its `job_id`; a worker service claims the row and runs it; the app polls the job's status. The
queue is the shared lfd-jobs queue (learnfromdata `shared/jobs/SPEC.md`): Postgres only, no Redis.

## Services

| Railway service | Start command | Runs |
| --- | --- | --- |
| `api` | `uvicorn app.main:app …` (pre-deploy `alembic upgrade head`) | requests; enqueues jobs |
| `worker` | `python -m app.worker` | queue `default`: lemma, image, grammar breakdown, lemma audio, flashcard exports (8 threads) |
| `worker-admin` | `python -m app.worker --queue admin` | queue `admin`: admin prefills from the Cards and Course tabs, one at a time |
| `cron` | `python -m app.crons.runner` (Railway cron) | scheduled jobs, see `api/app/crons/README.md` |
| `Postgres` | | data and the job queue |

All services use the same `api/` code and variables (`DATABASE_URL`, `OPENAI_API_KEY`, R2 keys,
`SENTRY_DSN`, …). Workers need no domain and no volume; generated media goes to R2.

## How a job runs

- `app/services/job_queue/queue.py` enqueues (`enqueue_lemma_job`, …) and reads status
  (`get_job_status`). The status JSON is unchanged: `job_id`, `status`
  (`pending` → `processing` → `completed` | `failed`), the job's fields (`term`, `concept_id`,
  `job_type`, …), `created_at`, `started_at`, `completed_at`, `result`, `error`.
- `app/worker.py` holds one handler per kind. Workers claim jobs with
  `SELECT … FOR UPDATE SKIP LOCKED`, so threads and replicas never take the same job. A worker
  stopped by a deploy finishes its current job first; a worker that dies leaves its lease to
  expire and the job is failed (jobs are not retried: they call paid APIs).
- Grammar breakdowns keep one active job per lemma. A queued job of a kind the API no longer
  has (the old Course's `grammar_practice_quiz`) is failed with a log line (`REMOVED_KINDS`).
- Card setup progress is in `card_setup_state`. An admin prefill run is its `admin_prefill` job
  (settings in the payload, one active run per prefill type); its live log is in `lfd_job_logs`
  (7 days, shared lfd-jobs `JobLog`). A second Stop on a running run ends it at once.
- Finished jobs are deleted after 7 days.

## Scaling

- Learners waiting (admin **Ops** tab, `user_waiting` stays up): add a replica to `worker`.
  Do not add API replicas for this.
- Admin prefills never wait behind learners (own queue and service).
- Rate limits are in memory per API process, so they are per replica if the API ever runs more
  than one.

## Local development

```bash
cd api
RUN_JOBS_IN_API=1 uvicorn app.main:app --reload       # small worker inside the API, or:
uvicorn app.main:app --reload                          # terminal 1
python -m app.worker                                   # terminal 2 (learner jobs)
python -m app.worker --queue admin                     # terminal 3 (admin prefills)
```
