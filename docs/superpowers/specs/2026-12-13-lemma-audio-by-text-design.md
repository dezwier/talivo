# Lemma audio per spoken text

## Why

A lemma has one clip (`assets/audio/{lemma_id}.mp3`, `lemma.audio_mtime`), spoken from its
canonical text. A learner whose text model is not the newest sees that model's version of the text
(`lemma_service/versions.py`) but hears the canonical clip. A canonical text that changed without
a new clip (a user edit, `lemma_prefill` with `generate_audio=False`) keeps the old clip.

Goal: nobody hears a text other than the one on their card. Non-goal: a clip per model. Two models
with the same text share one clip.

## Approaches

1. **Clip per lemma and spoken text (picked).** Same text, same clip, whichever model or edit
   produced it. A user edit is a new text and gets its own clip.
2. Clip per lemma and model, like `concept_image`. Needs a rule to share a clip between models with
   the same text, and misses user edits.
3. Keep one clip, remake it whenever the canonical text changes. Does not help learners on another
   model.

## Design

- Table `lemma_audio` (`lemma_id`, `text_key`, `asset_path`, `mtime`, `created_at`), primary key
  (`lemma_id`, `text_key`), cascade on lemma delete. `text_key` is the first 16 hex characters of
  the SHA-1 of the stripped text the learner is shown in the spoken script.
- Spoken script: the language's pronunciation script when the lemma has text in it, else the
  default script. "As shown" applies the same version overlay as `apply_versions`.
- Paths: clips from before this change keep `/assets/audio/{lemma_id}.mp3`; new ones go to
  `/assets/audio/{lemma_id}/{text_key}.mp3`. Remaking a clip keeps its path (new `?v=`).
- Serving (dictionary, lessons, a concept's lemmas): `audio_path` is the clip of the text shown to
  that user, null when there is none. The app then calls `POST /lemma-audio/generate`, as it does
  today for a lemma without audio; shipped builds need no update.
- `POST /lemma-audio/generate`: returns the clip of the text shown to the caller, else queues a job
  for that text. `force` remakes that clip. An editor's `term` is spoken instead of the text, and
  the clip is still stored under the shown text's key.
- Generating a lemma with audio stores the clip of its canonical text.
- `lemma.audio_mtime` stays the denormalized "has audio" flag for filters and the admin counts: the
  newest clip's mtime, null when the lemma has none. (My call: it no longer says the clip matches
  the canonical text; a missing clip is made on first play.)
- Deleting a concept deletes every clip of its lemmas.
- The table is the index with and without R2 (staging stores the bytes on disk).

## Existing clips

What a clip says was never recorded, so it is judged. A clip is kept as the clip of the
canonical text when the lemma has not changed since it was made (`lemma.updated_at` is null or not
later than `audio_mtime`; `updated_at` moves on every user edit and every regeneration), or when it
changed but its text cannot have: the lemma has versions and each has exactly the current text in
the spoken script (a newer model wrote the same text; only the description or IPA was edited).

- Migration `197_lemma_audio` creates the table and records the kept clips.
- Any other clip is not recorded: the lemma keeps `audio_mtime` but has no clip of its text.
  `python -m app.services.lemma_audio_backfill` lists them per language (dry run, the default) and
  makes them again with `--apply`. Until then such a clip is made on first play.
- Limits: clips from before migration 154 carry the bucket's upload time, not the time they were
  spoken; one of those that was already outdated then is still trusted. An edit that was later
  reverted to a version's text looks unchanged.

## Left to the builder

Module layout, batching of the list queries, test layout.
