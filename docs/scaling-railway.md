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
- Production (2026-08-14): `SHOW max_connections` is **500**. Current topology is 1 API + 2 workers × 30 = **90**, so there is headroom. Do not add an API replica without re-checking this. Reduce `pool_size`/`max_overflow` if a future plan shrinks `max_connections`.

## Resource limits (Railway)

- Set **memory** (and CPU if your plan allows) per service in the Railway dashboard so the platform can scale or restart cleanly.
- Suggested starting values:
  - **API**: 512 MB–1 GB memory.
  - **Worker**: 512 MB–1 GB memory (increase if jobs are large).
- If the API is OOM-killed, increase memory or add replicas and ensure heavy work is in the Worker.

## Health and readiness

| Endpoint   | Use for   | Behavior |
|-----------|-----------|----------|
| `GET /health` | Liveness  | Returns 200, `queue_mode`, and process-local `json_n` / `assets_n` (no DB check). |
| `GET /ready`  | Readiness | Returns 200 if DB is reachable, 503 otherwise. |

Railway supports **one** deploy healthcheck path. Production FastAPI uses **`/ready`** so a new replica is not given traffic until Postgres answers. Use `/health` for cheap liveness/manual checks. Humans use the admin-web **Ops** tab (polls `GET /api/v1/admin/ops`); do not point Railway at `/ops`.

## Observability (cheap)

- **Request duration:** logs `http request path= status= duration_ms= kind=` for dictionary / lesson generate / lesson complete, and for other JSON if `duration_ms` ≥ 250. Asset files are counted, not logged per request.
- **Queues:** admin `GET /api/v1/admin/ops` (Talivo admin **Ops** tab) returns ARQ waiting counts (`user_waiting` on `arq:queue`, `admin_cron_waiting` on `admin_cron`), pool checkout, `SHOW max_connections`, lemma indexes from migration 153, process-local hot-path p50/p95, and scale `hints`. Scale the **user worker** when `user_waiting` stays up, not the API. Railway still uses `/ready`; Sentry still owns exceptions.
- **Cron:** runner logs `cron job <id> duration_s=` and `cron scheduled pass jobs_run= duration_s=`. Cards-due notifications already log `scanned=` / `notified=` / `duration_s=`.
- **Sentry:** API uses `SENTRY_DSN` (`traces_sample_rate=0`). Flutter uses `--dart-define=SENTRY_DSN=...` or `assets/config/sentry_dsn.txt` (disabled when empty / debug).

## Production checks (Railway)

Verified 2026-08-14 on project `reliable-spontaneity` / production:

- **Cron:** live ticks run `python -m app.crons.runner` on `*/15` (logs: `Running cron job notifications` at :00/:15/:30/:45). Matches [`api/railway.cron.toml`](../api/railway.cron.toml). YAML in [`api/app/crons/crons.yaml`](../api/app/crons/crons.yaml) still decides what runs (notifications every tick; trophies and lemma_prefill at 00:15 UTC). Dashboard GraphQL can still show a stale `trophy_cron` / `5 0 * * *` overlay; ignore it when logs match the runner.
- **API image:** FastAPI backend builds with **Railpack**, not [`api/Dockerfile`](../api/Dockerfile). Do not point the FastAPI service at `api/railway.toml` (that file forces the Dockerfile and installs Chromium).
- **Flashcard export:** the Railpack image has the Playwright Python package but **not** Chromium, and WeasyPrint is not a dependency. Production export falls back to **HTML**; the Flutter client already shares `.html`. Keep Chromium off the API box (RAM). Logs: `flashcard export backend=html|playwright|weasyprint`.
- **Start command:** `alembic upgrade head && uvicorn ...`. Alembic head on production is `153_lemma_concept_lang_idx`; indexes `ix_lemma_concept_id_language_code` and `ix_lemma_language_code` exist (queried 2026-08-14). Re-check via `GET /api/v1/admin/ops` → `lemma_indexes` after deploys.
- **Healthcheck:** path `/ready`, timeout 30s.
- **Assets:** volume mounted at `/data/assets` on the FastAPI service (1 replica).
- **Connection math:** 1 API replica + 1 user worker + 1 admin worker, each `pool_size=10` / `max_overflow=20` → **up to 90** connections, plus short-lived cron. Postgres `max_connections` is **500** (verified 2026-08-14). Do not add an API replica until this still has headroom.
- **Sentry:** `SENTRY_DSN` is set on FastAPI.

## Future: assets and egress

- Images and audio can live in **object storage** (Cloudflare R2) and be served via a CDN. Set `ASSETS_BASE_URL` (public origin) plus `AWS_S3_BUCKET` / `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` / `AWS_ENDPOINT_URL` on FastAPI **and** both workers. New files dual-write to the Railway volume and R2; API JSON then returns absolute CDN URLs. Copy existing files once with `python scripts/copy_assets_to_object_storage.py` on the API box (`railway ssh`). Keep `/assets` on the API as fallback until you drop dual-write.
- **Do not add a second API replica until media is on the CDN.** Replicas cannot share the current volume. Extra **user workers** are fine whenever Ops shows a waiting generate line.
- Set the same R2 vars on workers so generate jobs upload straight to the bucket. `ASSETS_PUBLISH_BASE_URL` remains the fallback when R2 is unset.

## Troubleshooting: "Can't locate revision" on deploy

If the API service crashes on deploy with **"FAILED: Can't locate revision identified by '059_add_lv_ee'"** (or any revision), the cause is usually a **volume mounted at `/app`**.

- The container runs `alembic upgrade head` from `/app`. If a Railway **volume** is mounted at **`/app`**, it replaces the image’s `/app` (including `alembic/versions/`), so migration files are missing and Alembic fails.
- **Fix**: For the **API** service, do **not** mount a volume at `/app`. If you need persistent storage (e.g. for assets), mount the volume at a **subpath** such as `/app/data` or `/data`, and set `ASSETS_PATH` to that path (e.g. `/app/data` or `/data`). That way app code and `alembic/versions/` stay from the image.
- In Railway: open the API service → **Settings** → **Volumes**. If the mount path is `/app`, change it to `/app/data` (or `/data`) and set the `ASSETS_PATH` variable to the same path. Redeploy.
