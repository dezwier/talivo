# Data Model Documentation

## Overview

Talivo uses a relational database model with the following core entities:
- **User**: Application users
- **Language**: Supported languages
- **Topic**: User-created topics for organizing concepts
- **Concept**: Core concepts (words/phrases) that can have multiple language representations
- **Lemma**: Language-specific representation of a concept
- **UserLemmaScript**: User's progress tracking per lemma+script (Leitner system)
- **Exercise**: Practice sessions tracking
- **Lesson**: Learning sessions containing multiple exercises

## Entity Relationship Diagram

See [ERD.md](../api/ERD.md) for the visual diagram.

## Core Entities

### User
- **Purpose**: Represents application users
- **Key Fields**:
  - `id`: Primary key
  - `username`: Unique username
  - `email`: Unique email address
  - `lang_native`: User's native language code
  - `lang_learning`: Language the user is learning
- **Relationships**:
  - Has many Topics (creates)
  - Has many Concepts (creates)
  - Has many UserLemmaScript rows (tracks progress)
  - Has many Lessons

### Concept
- **Purpose**: User-created phrase that can be expressed in multiple languages (via Lemmas).
- **Key Fields**:
  - `id`: Primary key
  - `user_id`: Owner (required)
  - `term`: English (British) term (mandatory)
  - `description`: Concept description
  - `kind`: `words` or `sentences`, where the card lives (not null, default `sentences`)
  - `kind_suggestion`: Optional `words` or `sentences`, the kind the user is asked to move the card to
  - `needs_classification`: The card's kind has still to be checked (not null, default false)
  - `word_type`: Part of speech. Kind is where the card lives, format (`word_type`, `lemma.entry_kind`) what its text is; a sentences card can have a part of speech
  - `attribution`: Optional e.g. photo credit
  - `photo_created_at`: When the photo was taken (EXIF or manual)
  - `image_mtime`: Unix seconds when the concept JPEG exists in R2; null = no image
  - `created_at`, `updated_at`
- **Relationships**:
  - Belongs to User (required)
  - Linked to Topics via ConceptTopic (many-to-many)
  - Has many Lemmas (one per language)

### Lemma
- **Purpose**: Language-specific representation of a concept
- **Key Fields**:
  - `id`: Primary key
  - `concept_id`: Foreign key to Concept
  - `language_code`: Language code (FK to Language)
  - `ipa`: International Phonetic Alphabet pronunciation
  - `description`: Description in the target language
  - `audio_mtime`: Unix seconds when the lemma MP3 exists in R2; null = no audio
  - `term`: canonical term derived from the default script text
- **Relationships**:
  - Belongs to Concept
  - Belongs to Language
  - Has many UserLemmaScript rows

### UserLemmaScript
- **Purpose**: Tracks user's learning progress for a specific lemma+script using the Leitner spaced repetition system
- **Key Fields**:
  - `id`: Primary key
  - `user_id`: Foreign key to User
  - `lemma_id`: Foreign key to Lemma
  - `script_id`: Foreign key to Script
  - `leitner_bin`: Current Leitner box (0-7, where 0 is new/unlearned)
  - `last_review_time`: Last time the user reviewed this lemma+script
  - `next_review_at`: Scheduled next review time
- **Relationships**:
  - Belongs to User
  - Belongs to Lemma
  - Belongs to Script
  - Has many Exercises

### Exercise
- **Purpose**: Records individual practice attempts
- **Key Fields**:
  - `id`: Primary key
  - `user_lemma_script_id`: Foreign key to UserLemmaScript
  - `lesson_id`: Foreign key to Lesson
  - `exercise_type`: Type of exercise (e.g., "translation", "recognition")
  - `result`: Result of the exercise (e.g., "correct", "incorrect")
  - `start_time`, `end_time`: Timing information
- **Relationships**:
  - Belongs to UserLemmaScript
  - Belongs to Lesson

### Lesson
- **Purpose**: Groups exercises into learning sessions
- **Key Fields**:
  - `id`: Primary key
  - `user_id`: Foreign key to User
  - `learning_language`: Language being practiced (FK to Language)
  - `kind`: Type of lesson (e.g., "new_cards", "review")
  - `start_time`, `end_time`: Session timing
- **Relationships**:
  - Belongs to User
  - Belongs to Language (via learning_language)
  - Has many Exercises

### Theory cards (the Course)
- `theory_card`: one atomic grammar bit per (native, learning, `generation`, `step`): catalog fields (`name`, `cefr`, `scope`, `example`) plus the generated card (`content` JSON, `card_llm_model`) and its image (`image_path`, `image_mtime`, `image_model`). A card without `content` is not generated yet: `content` is SQL NULL then (never JSON `null`), and queries that only ask whether a card is made test `card_llm_model IS NOT NULL`. Reads check stored content by shape only (limits apply when a card is made). `card_failed_at` / `image_failed_at`: the last failed try of the nightly card or image job (cleared on success); work that failed within 7 days goes after all other work.
- `theory_question`: a card's question bank (`slug`, `type`, `kind`, `prompt`, `payload`, `printable`). Regenerating a card sets `retired_at` on old questions; they are never deleted, exercises keep pointing at them, and the picker skips retired ones.
- `user_theory_card`: a learner's deck and Leitner state (`leitner_bin`, `next_review_at`, `graduated_at`, `practiced_at` (set when a practice lesson answers one of the card's questions; Leitner untouched; migration `209_theory_practiced_at`)), same rule and intervals as word cards.
- `user_course`: pins a learner to a catalog `generation` per language pair; a new generation only reaches new learners.
- `course_catalog_failure`: one row per pair (`native_language_code`, `learning_language_code`, unique) whose last `theory_catalog` run failed, with `failed_at`; deleted when the pair's catalog is made. Pairs failed within 7 days go last. Not user data.
- `example_audio`: the clip of a theory card's example sentence, one per (`language_code`, `text_key`) (primary key; `text_key` as `lemma_audio`'s, of the stripped sentence), with `asset_path` (`/assets/audio/examples/{language_code}/{text_key}.mp3`, in R2 when it is on) and `mtime` (the URL's `?v=`). Made on first play (`POST /course/cards/{card_id}/examples/{index}/audio`); cards and regenerations with the same sentence share it, old ones stay. Not user data. Migration `210_example_audio`.
- `exercise.user_theory_card_id` and `exercise.theory_question_id` (nullable, indexed) link theory exercises (types `theory_discovery`, `theory_question`). Migration `208_theory_cards`.

### Symbols

A script's characters (Japanese hiragana and katakana first) as cards with Leitner bins. The content is files, not tables: `api/app/services/symbol_service/content/<language>_<deck>.json` (`order`, `name`, `script_code`, `example_script`, groups of symbols with a stable `key` such as `hiragana.ka`, unique within a language). A language has symbols when a file exists for it; adding a script is adding a file.

- `user_symbol_card`: a learner's deck and Leitner state per symbol (`user_id`, `language_code`, `symbol_key`, unique together as `uq_user_symbol_card`; `leitner_bin`, `next_review_at`, `last_review_time`, `graduated_at`), same rule and intervals as word and theory cards. Deleted with the account, a data reset, a language reset and `DELETE /symbols/progress`.
- `exercise.user_symbol_card_id` (nullable, indexed) links symbol exercises (types `symbol_discovery`, `symbol_match`, `symbol_trace`, `symbol_draw`). Migration `229_symbol_cards`.
- The old Course's `grammar_*` and `user_grammar*` tables, with its job settings in `lfd_cron_settings`, are dropped (migration `211_drop_old_course`, no downgrade). Practice time is lesson time only.

### Topic
- **Purpose**: User-created categories for organizing concepts
- **Key Fields**:
  - `id`: Primary key
  - `user_id`: Foreign key to User
  - `name`: Topic name
  - `word_type`: The deck's kind, `words` or `sentences`; its cards are all of this kind
  - `visibility`: Public or private. A public words deck with a level name is a level deck
  - `description`: Topic description
  - `icon`: Icon identifier
- **Relationships**:
  - Belongs to User
  - Has many Concepts

### Language
- **Purpose**: Supported languages in the system
- **Key Fields**:
  - `code`: Primary key (ISO 639-1 code, e.g., "en", "fr")
  - `name`: Language name
- **Relationships**:
  - Has many Lemmas
  - Has many Lessons (via learning_language)

## Database Migrations

All schema changes are managed through Alembic migrations in `api/alembic/versions/`. The history up to `180_lfd_jobs_v03` is squashed into one baseline (`baseline_schema.sql`); the earlier revisions are in git history.

## Model Files

Models are defined in `api/app/models/`:
- `user.py` - User model
- `concept.py` - Concept model
- `lemma.py` - Lemma model
- `user_lemma_script.py` - UserLemmaScript model
- `exercise.py` - Exercise model
- `lesson.py` - Lesson model
- `topic.py` - Topic model
- `language.py` - Language model
- `enums.py` - Enumeration types (CEFRLevel, etc.)

## Schema Validation

To ensure models match the database schema:
```bash
python api/scripts/validate_schemas.py
```

