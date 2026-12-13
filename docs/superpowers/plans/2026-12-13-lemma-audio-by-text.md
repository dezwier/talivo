# Lemma Audio Per Spoken Text Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every learner hears the clip of the text on their card; existing clips that may say an older text are found and made again.

**Architecture:** A `lemma_audio` table indexes one clip per lemma and spoken text (`text_key`). `lemma_service/audio_clips.py` owns keys, paths, lookup, storing and deleting; `audio_service.py` keeps only TTS and "make the clip of this lemma". `apply_versions` sets each response's `audio_path` from the text it shows.

**Tech Stack:** FastAPI, SQLModel, Alembic (Postgres), pytest (SQLite), Cloudflare R2 through `object_storage`.

**Spec:** `docs/superpowers/specs/2026-12-13-lemma-audio-by-text-design.md`

## Global Constraints

- `text_key` = first 16 hex characters of SHA-1 of the stripped shown text (UTF-8).
- Legacy clip path `/assets/audio/{lemma_id}.mp3`; new clip path `/assets/audio/{lemma_id}/{text_key}.mp3`; a remade clip keeps its path.
- Spoken script: pronunciation script text when the lemma has one, else default script text, each as shown to the user (version overlay).
- `lemma.audio_mtime` = newest clip's mtime, null when the lemma has no clip.
- Table is the index with and without R2. No `path.exists()` / `object_exists` checks for audio.
- Routers stay thin; files stay under ~400 lines; work lands on `development`.
- Never run the backfill with `--apply`, or any migration, against production from here.

## Review Focus

- Lemma without any `lemma_version` (user-made card): its canonical text is the shown text and its clip is served. Test in Task 2.
- A user edit of the text: the old clip is no longer served, `audio_path` is null. Test in Task 2.
- Two models with the same text: one clip, one TTS call. Test in Task 3.
- Editor `term` override: spoken text differs, clip stored under the shown text's key. Test in Task 3.
- Legacy clip of a lemma changed after it was made: not recorded by the migration rule, listed by the backfill dry run. Test in Task 5.

---

### Task 1: Table and clip store

**Files:**
- Create: `api/app/models/lemma_audio.py`, `api/app/services/lemma_service/audio_clips.py`
- Modify: `api/app/models/models.py` (export `LemmaAudio`)
- Test: `api/tests/test_lemma_audio_clips.py`

**Interfaces (produces):**
- `LemmaAudio(lemma_id PK FK lemma.id CASCADE, text_key PK str(16), asset_path str(255), mtime int, created_at)`
- `text_key(text: str) -> str`
- `legacy_asset_path(lemma_id: int) -> str`, `clip_asset_path(lemma_id: int, key: str) -> str`
- `get_clip(session, lemma_id: int, text: str) -> LemmaAudio | None`
- `clip_url(clip: LemmaAudio) -> str | None` (`public_asset_url(asset_path, version=mtime)`)
- `clip_bytes(clip: LemmaAudio) -> bytes | None`
- `store_clip(session, lemma_id: int, text: str, audio_bytes: bytes) -> LemmaAudio` — writes bytes (R2 or disk), upserts the row (`mtime = max(now, old + 1)`), sets `lemma.audio_mtime`, flushes; caller commits.
- `delete_clips(session, lemma_ids: Iterable[int]) -> None` — every row's file plus the legacy path, best effort; rows; caller commits.

- [ ] Tests: `text_key("  hola ") == text_key("hola")`, length 16; `store_clip` twice with the same text keeps one row and one path and raises mtime; two texts give two rows and two files; `delete_clips` removes rows and files; `lemma.audio_mtime` equals the newest clip's mtime.
- [ ] Implement, run `pytest tests/test_lemma_audio_clips.py -q`, commit.

### Task 2: Serve the clip of the shown text

**Files:**
- Modify: `api/app/services/lemma_service/audio_clips.py`, `versions.py` (`apply_versions` calls `apply_audio` for every target, with the versions it loaded), `response.py` and `lesson_service/generation.py` (stop building `audio_path` from `audio_mtime`), any other `build_lemma_response` caller without `apply_versions`
- Test: `api/tests/test_lemma_audio_clips.py`

**Interfaces (produces):**
- `spoken_texts(session, lemma_ids, order: Sequence[str] | None = None, versions: dict[int, list[LemmaVersion]] | None = None) -> dict[int, str]`
- `apply_audio(session, responses, order=None, versions=None) -> None` — sets `audio_path` to the clip URL of the shown text, else `None`; two queries per list (script texts, clips).

- [ ] Tests: lemma with versions OLD "banco"/NEW "banca", canonical "banca", clip stored for "banca": order `[NEW, OLD]` gets its URL, order `[OLD]` gets `None`; after `store_clip(..., "banco", ...)` order `[OLD]` gets the other URL. Lemma without versions gets its clip. After `update_lemma_for_editor` changes the text, `audio_path` is `None`. Pronunciation script text wins over default.
- [ ] Implement, run `pytest tests/test_lemma_audio_clips.py tests/test_lemma_versions.py tests/test_dictionary.py tests/lessons -q`, commit.

### Task 3: Make clips per text

**Files:**
- Modify: `api/app/services/audio_service.py` (drop `get_audio_file_path`, `get_lemma_audio_url`, `_read_lemma_audio_mtime`, `_stamp_lemma_audio_mtime`, `lemma_audio_bytes`, `lemma_has_audio`, `get_lemma_ids_with_audio`), `api/app/api/v1/endpoints/lemma_audio.py`, `api/app/services/job_queue/queue.py`, `api/app/worker.py`, `api/app/services/filter_service/queries.py` (has-audio = `audio_mtime` in both storage modes), `api/app/services/concept_service/deletion.py` (`delete_clips`)
- Test: `api/tests/test_lemma_audio_clips.py`, update `tests/test_lemma.py`, `tests/test_object_storage.py`

**Interfaces (produces):**
- `generate_and_store_lemma_audio(session, lemma, term_override: str | None = None, text: str | None = None) -> str` — `text` is the shown text the clip belongs to (default: canonical spoken text); speaks `term_override or text`; returns the spoken text.
- `generate_and_store_lemma_audio_by_id(lemma_id, term_override=None, text=None) -> str | None`
- `enqueue_lemma_audio_job(lemma_id, term_override=None, force=False, text: str | None = None)`; dedupe key `lemma_audio:{lemma_id}:{text_key}`.
- Worker result `audio_url` = URL of the clip made.

- [ ] Tests: `POST /lemma-audio/generate` as a user pinned to OLD with only the canonical clip stored returns 202 and queues `text="banco"`; with the clip present returns its bytes. Two versions with the same text: second user gets the bytes, TTS mock called once. Editor `term`: TTS mock gets the term, row key is the shown text's. Deleting the concept removes all clips.
- [ ] Implement, run `pytest tests -q -x` for the audio, lemma, storage and route-contract files, commit.

### Task 4: Migration

**Files:**
- Create: `api/alembic/versions/197_lemma_audio.py` (revises `196_concept_topic_position`)

- [ ] `upgrade`: create `lemma_audio`; select lemmas with `audio_mtime IS NOT NULL AND (updated_at IS NULL OR extract(epoch from updated_at) <= audio_mtime)` with their spoken text (pronunciation script text, else default script text); insert `(lemma_id, text_key, '/assets/audio/{id}.mp3', audio_mtime)` in batches of 5000, key computed in Python with the same function body as `text_key`. `downgrade`: drop the table.
- [ ] Verify the SQL on a local Postgres if one is configured for tests, else by reading; commit.

### Task 5: Backfill of outdated clips

**Files:**
- Create: `api/app/services/lemma_audio_backfill.py`
- Test: `api/tests/test_lemma_audio_backfill.py`

**Interfaces (produces):**
- `outdated_lemma_ids(session) -> list[int]` — lemmas with `audio_mtime` set, TTS-supported language, and no clip for their canonical spoken text.
- `run(apply: bool = False, limit: int | None = None) -> dict[str, int]` — count per language; with `apply`, makes each clip (errors logged and counted under `"errors"`, the run goes on).
- CLI: `python -m app.services.lemma_audio_backfill [--apply] [--limit N]`.

- [ ] Tests: a lemma with `audio_mtime` and no row is listed, one with a row for its text is not, one without `audio_mtime` is not; `run(apply=True)` with TTS mocked stores the clip and a second dry run lists nothing.
- [ ] Implement, run, commit.

### Task 6: Docs and full run

- [ ] Update `docs/media-r2.md` (keys table, lemma audio paragraph, the backfill command) and the `versions.py` module docstring (audio follows the shown text).
- [ ] `cd api && pytest tests/ -q` and `ruff check app tests` (whatever CI runs); fix; commit; push `development`.
