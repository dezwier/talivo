# Scaling on Railway

This doc describes how to scale the API (replicas, worker, DB, and resource limits) so the app stays responsive as usage grows. It complements [Railway: Heavy vs Light Jobs Setup](./railway-heavy-jobs-setup.md).

## Replicas (API)

- In Railway, you can run **multiple replicas** of the API service. Each replica gets its own CPU and memory; the load balancer spreads traffic across them.
- **Rate limiting**: When `REDIS_URL` is set, rate limits are stored in Redis so all replicas share the same per-user/per-IP limits. Without Redis, each replica has its own in-memory limit (effective limit = limit × number of replicas). So **enable Redis** before scaling to multiple API replicas.
- **Health and readiness**: Use `GET /health` for liveness and `GET /ready` for readiness. The readiness endpoint checks DB connectivity; configure Railway’s readiness probe to use `/ready` so replicas that cannot reach the DB are not sent traffic.

## Worker

- Heavy work (lemma generation, concept image generation) should run in a **separate Worker service** so the API stays responsive. See [Railway: Heavy vs Light Jobs Setup](./railway-heavy-jobs-setup.md).
- Before scaling API replicas, ensure Redis and the Worker are in place; otherwise heavy jobs run in-process on the API and can starve light requests.

## Database connections

- The API uses a connection pool: `pool_size=10`, `max_overflow=20` per process (see `api/app/core/database.py`). So each API replica can use up to **30** connections.
- Formula: **replicas × 30 + worker connections + headroom** must be **below** PostgreSQL’s `max_connections`.
- Example: 3 API replicas + 1 worker (e.g. 10 connections) → 3×30 + 10 = 100. Set Postgres `max_connections` to at least **100** (or higher if you run migrations/admin from the same DB). Railway’s default Postgres plans have a fixed `max_connections`; check the plan and reduce `pool_size`/`max_overflow` if needed.

## Resource limits (Railway)

- Set **memory** (and CPU if your plan allows) per service in the Railway dashboard so the platform can scale or restart cleanly.
- Suggested starting values:
  - **API**: 512 MB–1 GB memory.
  - **Worker**: 512 MB–1 GB memory (increase if jobs are large).
- If the API is OOM-killed, increase memory or add replicas and ensure heavy work is in the Worker.

## Health and readiness

| Endpoint   | Use for   | Behavior |
|-----------|-----------|----------|
| `GET /health` | Liveness  | Returns 200 and `queue_mode` (no DB check). |
| `GET /ready`  | Readiness | Returns 200 if DB is reachable, 503 otherwise. |

Configure Railway (or your orchestrator) so that:
- **Liveness** uses `/health`.
- **Readiness** uses `/ready` so traffic only goes to replicas that can reach the DB.

## Production checks (Railway)

Verified 2026-08-14 on project `reliable-spontaneity` / production:

- **Cron drift:** service `cron-jobs` still deploys `startCommand = python -m app.services.trophy_cron` on `5 0 * * *`. That module does not exist. Canonical config is [`api/railway.cron.toml`](../api/railway.cron.toml): `python -m app.crons.runner` every 15 minutes. Until the Railway start command/schedule match that file, notifications, trophies, and lemma_prefill do not run as the repo intends. Update the dashboard (or rely on the config file without an overriding start command); do not leave both.
- **API image:** FastAPI backend builds with **Railpack**, not [`api/Dockerfile`](../api/Dockerfile). Playwright Chromium from the Dockerfile is therefore **not** in the live API image. Flashcard PDF export that needs a browser will fail or must use HTML-only fallback until the API is built with the Dockerfile or Playwright is installed in the Railpack image.
- **Assets:** volume is mounted at `/data/assets` on the FastAPI service (1 replica).

## Future: assets and egress

- Today, images and audio are served from the API (`ASSETS_PATH` and `/assets`). This uses API CPU and Railway egress.
- When you grow, plan to store assets in **object storage** (e.g. Cloudflare R2, S3) and serve via a CDN. You can introduce an `ASSETS_BASE_URL` (or similar) for public URLs and keep the API as fallback or remove `/assets` from the API later.

## Troubleshooting: "Can't locate revision" on deploy

If the API service crashes on deploy with **"FAILED: Can't locate revision identified by '059_add_lv_ee'"** (or any revision), the cause is usually a **volume mounted at `/app`**.

- The container runs `alembic upgrade head` from `/app`. If a Railway **volume** is mounted at **`/app`**, it replaces the image’s `/app` (including `alembic/versions/`), so migration files are missing and Alembic fails.
- **Fix**: For the **API** service, do **not** mount a volume at `/app`. If you need persistent storage (e.g. for assets), mount the volume at a **subpath** such as `/app/data` or `/data`, and set `ASSETS_PATH` to that path (e.g. `/app/data` or `/data`). That way app code and `alembic/versions/` stay from the image.
- In Railway: open the API service → **Settings** → **Volumes**. If the mount path is `/app`, change it to `/app/data` (or `/data`) and set the `ASSETS_PATH` variable to the same path. Redeploy.
