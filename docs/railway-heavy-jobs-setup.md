# Railway: Heavy vs Light Jobs Setup

This doc describes how to run the API with **separate web and worker services** on Railway so that heavy jobs (lemma generation, image generation) do not block light requests.

## Architecture

- **Web service**: FastAPI only. Enqueues heavy jobs to Redis and returns `job_id`; serves all light requests (auth, CRUD, lesson/exercise generation, job status).
- **Worker service**: Same codebase, different start command. Consumes jobs from Redis and runs lemma generation and image generation.
- **Redis**: Job queue. Both web and worker connect to the same Redis (Railway Redis plugin/template).

When `REDIS_URL` is **not** set (e.g. local dev), the web service uses an **in-process** lemma queue and image generation is synchronous (blocking). No worker is needed.

## What to do on Railway

### 1. Add Redis

1. In your Railway project: **New** → **Database** or **Template** → **Redis** (or use the Redis plugin if available).
2. Railway will create a service and expose `REDIS_URL` (or `REDISHOST`, `REDISPORT`, `REDISPASSWORD`). Note the variable name your Redis service uses.

### 2. Web service (existing API)

1. Use the **same** repo and Dockerfile as today (e.g. `api/` with `Dockerfile`).
2. **Start command**: keep your current command, e.g.  
   `sh -c "alembic upgrade head && uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000}"`  
   Do **not** run the worker here.
3. **Variables**:  
   - Reference the Redis service so the web gets `REDIS_URL` (Railway: Variables → Reference from Redis service).  
   - Keep all existing vars: `DATABASE_URL`, `GOOGLE_GEMINI_API_KEY`, `SECRET_KEY`, `ASSETS_PATH`, etc.
4. **Migrations**: Keep running them in this service’s start command (as above). Do **not** run migrations in the worker.

### 3. Worker service (new)

1. **New service** in the same project, from the **same** repo (e.g. same `api/` directory).
2. **Build**: Same Dockerfile as the web service.
3. **Start command** (no uvicorn, no migrations):  
   `arq app.worker.WorkerSettings`  
   So the worker only runs the ARQ worker process.
4. **Variables**:  
   - Same as the web service: `DATABASE_URL`, `REDIS_URL` (reference from Redis), `GOOGLE_GEMINI_API_KEY`, `ASSETS_PATH`, etc.  
   - The worker needs DB and Redis to process jobs and (for images) to write assets if using a volume.
5. **No migrations** in the worker start command.

### 4. Attach Redis to both services

- In the **web** service: Variables → add/reference `REDIS_URL` from the Redis service.
- In the **worker** service: Variables → add/reference `REDIS_URL` from the Redis service.

### 5. Scaling and cost

- **Web**: 1 replica (or more for HA). Size for normal request load.
- **Worker**: Start with 1 replica; add more if the queue backs up.
- **Redis**: Small instance is usually enough. Upgrade if you store a lot of job metadata.
- You pay for web + worker + Redis (and DB). Separating workers often increases cost slightly but keeps the app responsive.

### 6. Assets / image storage

- Today images are written to the filesystem (`ASSETS_PATH`). On Railway, **volumes are per service**, so the worker’s filesystem is not visible to the web.
- **Option A (recommended)**: Store generated images in **object storage** (e.g. S3, Cloudflare R2) and save only the URL in the DB. Web and worker both use the URL; no shared volume.
- **Option B**: Keep the worker writing to its own volume and have the web serve images from a shared volume or from object storage after the worker uploads there. For a first version, you can keep image generation on the worker and have it write to object storage (or an ingest endpoint on the web) so the web can serve the image URL.

## Summary

| Item            | Action |
|-----------------|--------|
| Redis           | Add Redis (template/plugin) in the same project; note `REDIS_URL`. |
| Web service     | Same build and start command; add `REDIS_URL`; run migrations in start command. |
| Worker service  | New service, same build; start command: `arq app.worker.WorkerSettings`; same env as web (no migrations). |
| Migrations      | Run only on web deploy. |
| Scaling         | Web: 1+ replica. Worker: 1 to start; increase if queue backs up. |
| Cost            | Pay for web + worker + Redis (+ DB). |

Result: heavy jobs (lemmas, images) run only in the worker; the web API stays responsive for light requests.
