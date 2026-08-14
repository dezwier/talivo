# Media: R2 + Postgres (no Railway volume)

Canonical contract for concept images, lemma audio, and profile photos.
Agents: read this before touching image/audio persist, `/assets`, or API replicas.

## Does production depend on `/data/assets`?

**No, not in code.** When R2 credentials are set (`object_storage_enabled()`), FastAPI / workers / admin cron:

- **put** bytes to Cloudflare R2
- **stamp** Postgres (`concept.image_mtime` / `lemma.audio_mtime`)
- **never** read, write, glob, or `FileResponse` the volume
- **do not** mount `StaticFiles` at `/assets`

Phones load `https://media.talivo.org/assets/...` from JSON. Old app builds that still hit Railway `/assets/{id}.jpg` get **404**.

The Railway volume may still be **attached** until ops unmounts it. That is leftover disk, not a runtime dependency. Unmount after a green deploy (checklist below). Then a second API replica is allowed.

Local pytest / unset R2 credentials still use disk + `/assets` (`ASSETS_PATH`). Do not point tests at production R2 (`api/tests/conftest.py` clears AWS keys).

## Pattern

```text
bytes  → Cloudflare R2 (CDN: https://media.talivo.org)
index  → Postgres (null mtime = no media)
JSON   → absolute CDN URL with ?v={mtime}
phones → GET the CDN; API is not a file server
```

```mermaid
flowchart LR
  phones[Phones]
  api[FastAPI / workers]
  db[(Postgres)]
  r2[R2 CDN]
  phones -->|"dictionary / lessons JSON"| api
  api -->|"has media? version?"| db
  phones -->|"jpg / mp3"| r2
  api -->|"put on generate"| r2
```

Do **not** reintroduce: Redis as a media index, HEAD-on-every-dictionary-row, dual-write to the volume, or inventing `/assets/{id}.jpg` in Flutter when JSON omitted a URL.

## Keys and columns

| Kind | R2 key | Postgres |
|------|--------|----------|
| Concept JPEG | `assets/{concept_id}.jpg` | `concept.image_mtime` (unix seconds, null = none) |
| Lemma MP3 | `assets/audio/{lemma_id}.mp3` | `lemma.audio_mtime` |
| Profile JPEG | `assets/users/{username}.jpg` | `user.image_url` stored as `/assets/users/{username}.jpg`; prefix `ASSETS_BASE_URL` at **read** time |

Language **flags** stay in the git image (`api/assets/images/languages`), not R2 and not the volume.

URL builder: `ASSETS_BASE_URL` + path + `?v={mtime}`. Existence is the column, never `path.exists()`. Pass mtime from the row already in memory (`get_concept_image_url(..., version=concept.image_mtime)`).

Migration: `154_media_mtime`. Boot (FastAPI lifespan only): `backfill_media_mtimes()` lists the bucket and stamps **null** columns only.

## Writes and deletes

When R2 is on:

- `put_public_bytes` is **required**. Fail the generate if R2 fails (no silent disk-only save).
- Stamp mtime to `now` on the **caller’s** DB session (do not open a nested SQLite session).
- Delete: `delete_object` + clear mtime / `user.image_url`.
- Workers put straight to the bucket. `ASSETS_PUBLISH_BASE_URL` is **only** the fallback when R2 is unset.

Audio: Flutter plays the CDN URL when `audio_path` is already `https://` and not force-refresh. Otherwise `POST /lemma-audio/generate`: API `head`/`get` R2; on miss, TTS → put → stamp → return bytes.

Filters (`has_images` / `has_audio`): SQL `image_mtime IS NOT NULL` / `audio_mtime IS NOT NULL` when R2 is on.

## Env (same on FastAPI, user worker, admin cron worker)

```text
ASSETS_BASE_URL=https://media.talivo.org
AWS_S3_BUCKET=...
AWS_ACCESS_KEY_ID=...
AWS_SECRET_ACCESS_KEY=...
AWS_ENDPOINT_URL=https://<accountid>.r2.cloudflarestorage.com
AWS_REGION=auto
```

`object_storage_enabled()` is true when bucket + access key + secret are all non-empty.

Leave `ASSETS_PATH` unused (or clear it) after the volume is unmounted. Do not set `ASSETS_PUBLISH_BASE_URL` on production once R2 is on.

## Code map

| Concern | Where |
|---------|--------|
| Gate + put/get/head/delete/list | `api/app/services/object_storage.py` |
| Image persist / URLs / delete | `api/app/services/image_service.py` |
| Audio persist / URLs / bytes | `api/app/services/audio_service.py` |
| Boot backfill | `api/app/services/media_backfill.py` (called from `app_factory` lifespan) |
| Skip `/assets` StaticFiles | `api/app/core/app_factory.py` |
| SQL has_image / has_audio | `api/app/services/filter_service.py` |
| Flutter CDN play vs POST generate | `app/lib/src/features/dictionary/data/lemma_audio_service.dart` |
| Do not invent `/assets/{id}.jpg` | `app/lib/src/core/images/concept_image_cache.dart` |

## Scaling further

Volume mounts are **not shareable** across API replicas. That is why `/data/assets` blocked a second FastAPI copy. R2 + Postgres removes that constraint.

After unmount (ops, not a code change):

1. Confirm JSON image/audio URLs are `https://media.talivo.org/...`, Ops `assets_n` stays flat (no Railway `/assets` traffic), and a new upload appears in the **bucket** only.
2. Unmount `/data/assets` from FastAPI. Clear or ignore `ASSETS_PATH`.
3. **Then** a second API replica is allowed.

Connection math (`pool_size=10` + `max_overflow=20` = **30** per process; Postgres `max_connections` **500** as of 2026-08-14):

| Topology | Peak pool |
|----------|-----------|
| 1 API + 2 workers (today) | 90 |
| 2 API + 2 workers | 120 |
| 2 API + 3 workers | 150 |

Stay well under 500; include short-lived cron. Re-check `SHOW max_connections` before adding processes.

Scale **user workers** when admin Ops `user_waiting` stays up — that is independent of the volume and of API replicas. Redis must be on before multiple API replicas (shared rate limits).

Not this wave (do not add by default): Prometheus, generate quotas, extra API replica before unmount.

## Agent rules

- Preserve R2 key paths and JSON CDN URLs unless the task explicitly changes the contract.
- When R2 is on, do not write `ASSETS_PATH`, glob `/data/assets`, or remount `StaticFiles` at `/assets`.
- Do not add a second FastAPI replica until the volume is unmounted.
- Do not run `python scripts/copy_assets_to_object_storage.py` against production unless the task says so (it mutates the bucket).
- Language flags: git image only.
- Profile photos: keep storing the relative `/assets/users/...` path; prefix at read.
