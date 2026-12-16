# Media: R2 + Postgres (no Railway volume)

Canonical contract for concept images, lemma audio, and profile photos.
Agents: read this before touching image/audio persist, `/assets`, or API replicas.

## Does production depend on `/data/assets`?

**No.** When R2 credentials are set (`object_storage_enabled()`), FastAPI / workers / admin cron:

- **put** bytes to Cloudflare R2
- **stamp** Postgres (`concept_image` / `lemma_audio` rows, `concept.image_mtime` / `lemma.audio_mtime`)
- **never** read, write, glob, or `FileResponse` the volume
- **do not** mount `StaticFiles` at `/assets`

Phones load `https://media.talivo.org/assets/...` from JSON. The API's `/assets/...` route (lfd-media `media_router`) redirects to the CDN (staging, without a public origin: serves the bytes).

`/data/assets` was **unmounted** from FastAPI (2026-08-14). The volume `archipelago-volume` still exists on Railway as leftover files; deleting it is optional cleanup, not required. A second API replica is allowed.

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
  phones -->|"webp / mp3"| r2
  api -->|"put on generate"| r2
```

Do **not** reintroduce: a cache (Redis or other) as a media index, HEAD-on-every-dictionary-row, dual-write to the volume, or inventing `/assets/{id}.webp` in Flutter when JSON omitted a URL.

## Keys and columns

| Kind | R2 key | Postgres |
|------|--------|----------|
| Concept image (WebP), one per image model | `assets/{concept_id}.webp` (images from before versions, model gpt-5-mini), `assets/{concept_id}/{model}.webp` (later models) | `concept_image` row per concept and model (`asset_path`, `mtime`); `concept.image_mtime` = the newest version's mtime (null = none) |
| Lemma MP3, one per spoken text | `assets/audio/{lemma_id}.mp3` (clips from before clips per text), `assets/audio/{lemma_id}/{text_key}.mp3` (later ones) | `lemma_audio` row per lemma and text (`asset_path`, `mtime`); `lemma.audio_mtime` = the newest clip's mtime (null = none) |
| Theory card example MP3, one per language and sentence | `assets/audio/examples/{language_code}/{text_key}.mp3` | `example_audio` row per language and text (`asset_path`, `mtime`), made on first play (`course_service/example_audio.py`) |

Concept images keep one version per AI image model (`api/app/services/image_service/versions.py`,
migration `188_concept_image_versions`): a new model's image never overwrites another model's. A user
sees the version of their picked image model, else the next one down the admin's list
(`ai_model_service`). Uploads are stored as the current image model's version. Deleting a concept's
image removes every version.

Lemma audio keeps one clip per spoken text (`api/app/services/lemma_service/audio_clips.py`,
migration `197_lemma_audio`): a learner hears the clip of the text on their card, which depends on
their text model (lemma versions) and on edits. Models that write the same text share a clip. A
response's `audio_path` is the clip of the text it shows, null when there is none; the app then calls
`POST /lemma-audio/generate`, which makes it. `lemma.audio_mtime` only says the lemma has some clip
(filters, admin counts). Clips from before this were kept only when their lemma's text cannot have changed
since they were made (migration 197); `python -m app.services.lemma_audio_backfill [--apply] [--limit N]` lists the
others (dry run) and makes them again.
British English (`en`) was spoken by the American voice until 2026-12-15; `python -m app.services.british_audio_to_american
[--apply]` gave those clips to the American lemmas of the same text and removed them, so British clips are made
again with the British voice on first play.

Images are the shared standard (learnfromdata `shared/media/SPEC.md`, "Formats", `lfd_media.optimize`):
concept images a WebP centre square of at most 1024 px (`concept_image_webp`). Before 2026-12 they were
JPEGs (`{id}.jpg`, some legacy ones 300x300). The backfill
`python -m app.services.image_webp_backfill [--dry-run] [--delete-old]` converts the stored concept
JPEG/PNGs. The API's `/assets/{name}.jpg` redirects to
`{name}.webp` once it exists (`legacy_image_router`), but the CDN does not: shipped builds replay cached
JSON with `https://media.talivo.org/assets/{id}.jpg`, so keep the JPEGs (no `--delete-old`) until those
builds are gone, or add a Cloudflare rule on media.talivo.org that redirects `*.jpg` to `*.webp`.

Language **flags** stay in the git image (`api/assets/images/languages`), not R2 and not the volume.

URL builder: `MEDIA_PUBLIC_URL` + path + `?v={mtime}`. Existence is the column, never `path.exists()`. For lists, resolve the versions in one query (`concept_image_urls(session, concept_ids, user_model_order(user, "image"))`); `get_concept_image_url(concept_id)` is for a single concept.

Migration: `154_media_mtime`. One-shot: `backfill_media_mtimes()` lists the bucket and stamps **null** columns only. Run via `python -m app.services.media_backfill`. FastAPI lifespan does **not** list R2 on boot.

## Writes and deletes

When R2 is on:

- `put_public_bytes` is **required**. Fail the generate if R2 fails (no silent disk-only save).
- Stamp mtime to `now` on the **caller’s** DB session (do not open a nested SQLite session).
- Delete: `delete_object` every version + its `concept_image` rows, clear mtime (`delete_versions`).
- Workers put straight to the bucket. `ASSETS_PUBLISH_BASE_URL` is **only** the fallback when R2 is unset.

Audio: Flutter plays the CDN URL immediately via `UrlSource` when `audio_path` is already `https://` and not force-refresh. Upcoming lesson clips are prefetched into a memory cache (TTS generate for new cards that have no URL yet). Start/stop is serialized so lesson autoplay cannot stall behind the previous clip. Otherwise `POST /lemma-audio/generate`: the clip of the text the caller is shown, from its `lemma_audio` row (`get` R2); on miss, a TTS job → put → row.

Filters (`has_images` / `has_audio`): SQL `image_mtime IS NOT NULL` when R2 is on / `audio_mtime IS NOT NULL` always.

## Env (same on FastAPI, user worker, admin cron worker)

```text
MEDIA_PUBLIC_URL=https://media.talivo.org
MEDIA_BUCKET=...
MEDIA_ACCESS_KEY_ID=...
MEDIA_SECRET_ACCESS_KEY=...
MEDIA_ENDPOINT_URL=https://<accountid>.r2.cloudflarestorage.com
MEDIA_REGION=auto
```

`object_storage_enabled()` is true when bucket + access key + secret are all non-empty. Without `MEDIA_PUBLIC_URL` (staging's private bucket) URLs stay `/assets/...` and the API serves them from the bucket.

Leave `ASSETS_PATH` unused (or clear it) after the volume is unmounted. Do not set `ASSETS_PUBLISH_BASE_URL` on production once R2 is on.

## Code map

| Concern | Where |
|---------|--------|
| Gate + put/get/head/delete/list | `api/app/services/object_storage.py` |
| Image persist / URLs / delete | `api/app/services/image_service/service.py` |
| Audio clips: persist / URLs / bytes | `api/app/services/lemma_service/audio_clips.py` (TTS: `api/app/services/audio_service.py`) |
| Theory card example clips | `api/app/services/course_service/example_audio.py` (bytes through `audio_clips`) |
| Boot backfill | `api/app/services/media_backfill.py` (`python -m app.services.media_backfill`, not FastAPI lifespan) |
| Skip `/assets` StaticFiles | `api/app/core/app_factory.py` |
| SQL has_image / has_audio | `api/app/services/filter_service/queries.py` |
| Flutter CDN play vs POST generate | `app/lib/src/features/dictionary/data/lemma_audio_service.dart` |
| JPEG to WebP backfill | `api/app/services/image_webp_backfill.py` |
| Old `.jpg` links to the WebP | `legacy_image_router` in `api/app/services/object_storage.py` |
| Do not invent `/assets/{id}.webp` | `app/lib/src/core/images/concept_image_cache.dart` |

## Scaling further

Volume mounts are **not shareable** across API replicas. That is why `/data/assets` blocked a second FastAPI copy. It is unmounted; R2 + Postgres is the path.

To add a second API replica:

1. Confirm JSON image/audio URLs are `https://media.talivo.org/...` and Ops `assets_n` stays flat.
2. Re-check connection math below.
3. Set FastAPI replicas to 2. Rate limits are per replica (in memory), so each replica allows the full limit.

Connection math (`pool_size=10` + `max_overflow=20` = **30** per process; Postgres `max_connections` **500** as of 2026-08-14):

| Topology | Peak pool |
|----------|-----------|
| 1 API + 2 workers (today) | 90 |
| 2 API + 2 workers | 120 |
| 2 API + 3 workers | 150 |

Stay well under 500; include short-lived cron. Re-check `SHOW max_connections` before adding processes.

Scale **user workers** when admin Ops `user_waiting` stays up — that is independent of the volume and of API replicas. Rate limits are per API replica (in memory).

Not this wave (do not add by default): Prometheus, generate quotas, extra API replica before unmount.

## Agent rules

- Preserve R2 key paths and JSON CDN URLs unless the task explicitly changes the contract.
- When R2 is on, do not write `ASSETS_PATH`, glob `/data/assets`, or remount `StaticFiles` at `/assets`.
- Do not remount `/data/assets` on FastAPI. Do not add a second FastAPI replica without re-checking connection math in this doc.
- Language flags: git image only.
- Profiles have no photo: a user stores one of the shared avatar ids (`user.avatar`, learnfromdata
  `shared/account/SPEC.md`, "Avatars"), drawn on the phone. Do not add profile image uploads. The old
  photos under `assets/users/` are no longer referenced.
