# Railway: Heavy vs Light Jobs Setup

This doc describes how to run the API with **separate web and worker services** on Railway so that heavy jobs (lemma generation, image generation, admin prefills) do not block light requests.

## Architecture

- **Web service**: FastAPI only. Enqueues heavy jobs to Redis and returns `job_id` (or admin cron run id); serves all light requests (auth, CRUD, lesson/exercise generation, job status).
- **User worker service**: Same codebase, different start command. Consumes the default ARQ queue and runs user-facing lemma generation, image generation, and grammar breakdown jobs.
- **Admin cron worker service**: Same codebase, dedicated start command. Consumes the `admin_cron` queue only and runs admin-triggered batch prefills (image, lemma, grammar breakdown) without competing with user jobs.
- **Admin web service** (`admin-web/`): Static React dashboard (nginx). Calls the API over HTTPS; not a backend. See [admin-web/README.md](../admin-web/README.md) for deploy steps and CORS.
- **Redis**: Job queue and admin cron run metadata/logs. Web and both workers connect to the same Redis (Railway Redis plugin/template).

When `REDIS_URL` is **not** set (e.g. local dev), the web service uses an **in-process** lemma queue and image generation is synchronous (blocking). Admin cron prefills fall back to an in-process thread in non-production environments only; in production, admin prefills require Redis and the admin cron worker.

## What to do on Railway

### 1. Add Redis

1. In your Railway project: **New** → **Database** or **Template** → **Redis** (or use the Redis plugin if available).
2. Railway will create a service and expose `REDIS_URL` (or `REDISHOST`, `REDISPORT`, `REDISPASSWORD`). Note the variable name your Redis service uses.

### 2. Web service (existing API)

1. Use the **same** repo and Dockerfile as today (e.g. `api/` with `Dockerfile`).
2. **Start command**: keep your current command, e.g.  
   `sh -c "alembic upgrade head && uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000}"`  
   Do **not** run any worker here.
3. **Variables**:  
   - Reference the Redis service so the web gets `REDIS_URL` (Railway: Variables → Reference from Redis service).  
   - Keep all existing vars: `DATABASE_URL`, `GOOGLE_GEMINI_API_KEY`, `SECRET_KEY`, `ASSETS_PATH`, etc.
4. **Migrations**: Keep running them in this service’s start command (as above). Do **not** run migrations in worker services.

### 3. User worker service

1. **New service** in the same project, from the **same** repo (e.g. same `api/` directory).
2. **Build**: Same Dockerfile as the web service.
3. **Start command** (no uvicorn, no migrations):  
   `arq app.worker.WorkerSettings`  
   So the worker only runs user-facing ARQ jobs on the default queue.
4. **Variables**:  
   - Same as the web service: `DATABASE_URL`, `REDIS_URL` (reference from Redis), `GOOGLE_GEMINI_API_KEY`, `ASSETS_PATH`, etc.  
   - The worker needs DB and Redis to process jobs and (for images) to write assets if using a volume.
5. **No migrations** in the worker start command.

### 4. Admin cron worker service

1. **New service** in the same project, from the **same** repo.
2. **Build**: Same Dockerfile as the web service.
3. **Start command** (no uvicorn, no migrations):  
   `arq app.worker.AdminCronWorkerSettings`  
   This worker listens only to the `admin_cron` queue for admin batch prefills triggered from the admin web UI.
4. **Variables**: Same as the user worker (`DATABASE_URL`, `REDIS_URL`, Gemini keys, etc.).
5. **Scaling**: Start with 1 replica (`max_jobs=3` allows all three prefill job types to run concurrently). Add replicas only if admin batches queue up.
6. **No migrations** in this worker start command.

### 5. Attach Redis to all services

- In the **web** service: Variables → add/reference `REDIS_URL` from the Redis service.
- In the **user worker** service: Variables → add/reference `REDIS_URL` from the Redis service.
- In the **admin cron worker** service: Variables → add/reference `REDIS_URL` from the Redis service.

### 6. Scaling and cost

- **Web**: 1 replica (or more for HA). Size for normal request load.
- **User worker**: Start with 1 replica; add more if the default queue backs up.
- **Admin cron worker**: 1 replica is usually enough for batch prefills.
- **Redis**: Small instance is usually enough. Upgrade if you store a lot of job metadata or admin cron logs.
- You pay for web + user worker + admin cron worker + Redis (and DB). Separating workers keeps the app responsive during admin batch jobs.

### 7. Assets / image storage

- Concept images are **not stored in the database**. The canonical URL is `/assets/{concept_id}.jpg`, served from the **web API** `ASSETS_PATH` volume.
- On Railway, **volumes are per service**. The admin cron worker and user worker each have their own filesystem unless you configure publishing.
- **Recommended for split web + workers**: set on **admin cron worker** and **user worker** (not on web):
  - `ASSETS_PUBLISH_BASE_URL` = public web API origin, e.g. `https://your-api.up.railway.app`
  - Same `API_CLIENT_SECRET` as web (for `X-API-Key` on the internal upload call)
  - Generated images are POSTed to `/api/v1/concept-image/upload/{id}` on the web service, which writes to the **web** volume.
- **Web service**: mount volume at `/data`, set `ASSETS_PATH=/data/assets`. Do **not** set `ASSETS_PUBLISH_BASE_URL` on web.
- **Long term**: object storage (S3/R2) with URL in DB avoids per-service volume issues entirely.

### 8. Local development

Run three processes in separate terminals:

```bash
# Terminal 1 — API
cd api && uvicorn app.main:app --reload

# Terminal 2 — user jobs worker (requires REDIS_URL)
cd api && arq app.worker.WorkerSettings

# Terminal 3 — admin cron worker (requires REDIS_URL for admin prefill UI)
cd api && arq app.worker.AdminCronWorkerSettings
```

Set `REDIS_URL=redis://localhost:6379` (or your local Redis) in all three.

## Summary

| Item | Action |
|------|--------|
| Redis | Add Redis (template/plugin) in the same project; note `REDIS_URL`. |
| Web service | Same build and start command; add `REDIS_URL`; run migrations in start command. |
| User worker | New service, same build; start command: `arq app.worker.WorkerSettings`; same env as web (no migrations). |
| Admin cron worker | New service, same build; start command: `arq app.worker.AdminCronWorkerSettings`; same env as web (no migrations). |
| Admin web | New service, root `admin-web/`; Dockerfile + nginx; set `VITE_API_CLIENT_KEY`; add admin URL to API `CORS_ORIGINS`. |
| Migrations | Run only on web deploy. |
| Scaling | Web: 1+ replica. User worker: 1 to start. Admin cron worker: 1 for batch prefills. |
| Cost | Pay for web + user worker + admin cron worker + Redis (+ DB). |

Result: user-facing jobs and admin batch prefills run only in worker processes; the web API stays responsive for app users.
