# API Documentation

## Overview

The Talivo API is a RESTful API built with FastAPI. It provides endpoints for managing language learning data including concepts, lemmas, exercises, and user progress.

## Base URL

- **Production**: `https://archipelago-production.up.railway.app`
- **Development**: `http://localhost:8000`

## API Versioning

All endpoints are prefixed with `/api/v1/`.

## Interactive Documentation

FastAPI automatically generates interactive API documentation:

- **Swagger UI**: `http://localhost:8000/docs` (when running locally)
- **ReDoc**: `http://localhost:8000/redoc` (when running locally)

These docs are always up-to-date with the code and include:
- All available endpoints
- Request/response schemas
- Try-it-out functionality
- Authentication requirements

## Authentication

Most endpoints require a JWT from `POST /api/v1/auth/firebase` (`{"id_token": <Firebase ID token>}`).

### Authentication Header

```
Authorization: Bearer <token>
```

## Endpoints Overview

### Authentication
- `POST /api/v1/auth/firebase` - Exchange a Firebase ID token for an app session (creates the user on first sign-in)
- `DELETE /api/v1/account/data` - Delete the user's data, keep the account
- `DELETE /api/v1/account` - Delete the account and its Firebase user

### Languages
- `GET /api/v1/languages` - Get all supported languages

### Kinds (words and sentences)

Every card and deck has a kind, `words` or `sentences`: the subject (Words or Phrases) it lives in.
A deck holds cards of its kind only; saving a card into a deck of the other kind is a 400. Card
and dictionary responses carry `kind`; a topic's kind is `word_type`. Requests without `kind`,
`word_type` or `card_kinds` mean: a new deck is a sentences deck, card lists hold both kinds.
`filter_config.card_kinds` (`words`, `sentences` or both) filters on the stored kind.

### Topics
- `GET /api/v1/topics` - Get user's topics; `word_type=words|sentences` lists one kind (also on `/topics/your-islands` and `/topics/shared-with-me`)
- `POST /api/v1/topics` - Create a topic (`word_type`, default `sentences`)
- `PUT /api/v1/topics/{id}` - Update a topic (not its kind)
- `DELETE /api/v1/topics/{id}` - Delete a topic
- `POST /api/v1/topics/{id}/move-kind` - Move a deck (first owner or admin): `{kind, dry_run}` answers `{kind, moved_cards, dropped_cards, left_decks: [{topic_id, name, cards}], hidden_left_decks}`; `dry_run` writes nothing. The caller's own cards (every card, for an admin) move with it and leave their other decks of the old kind; the rest, and cards in a level deck, only leave the moved deck (`dropped_cards`). `left_decks` names the decks the caller can see (public, owned, co-owned or shared with them), `hidden_left_decks` counts the others. 400 for a level deck, or a move that would make one (a public words deck with a level name)

### Concepts
- `POST /api/v1/concepts/generate-only` - Create a concept (card setup); `kind` (omitted, as old app versions do: the kind of its topics, else `sentences`, and the card is not classified, so it never gets a kind suggestion)
- `POST /api/v1/concepts/{id}/move-kind` - Move a card (its creator or an admin): body and answer as for a topic; it leaves all its decks. 400 for a card in a level deck
- `GET /api/v1/concepts/kind-suggestions` - The caller's cards the model judged to be of the other kind, unanswered: `[{concept_id, term, kind, suggested_kind, decks: [{topic_id, name}]}]`; `decks`: the decks it leaves when moved (`name` null for one the caller cannot see; empty for a card in a level deck, which stays)
- `POST /api/v1/concepts/kind-suggestions/answer` - `{concept_ids, accept}`: move them or keep them, answers `{moved}`; they are not asked about again. Cards that are not the caller's, have no suggestion or no longer exist are skipped
- `GET /api/v1/concepts/{id}` - A card the caller may see (their dictionary, a public topic, or a topic shared with them); else 404
- `PUT /api/v1/concepts/{id}` - Update a concept
- `DELETE /api/v1/concepts/{id}` - Delete a concept
- `GET /api/v1/concepts/{id}/card-setup-status`, `GET /api/v1/concepts/daily-quota`, `GET /api/v1/concepts/count/total` (`kind` counts one kind)

### Dictionary
- `POST /api/v1/dictionary` - Dictionary page (concepts with lemmas); also `/topic-counts`, `/facet-counts`

### Lemmas
- `GET /api/v1/lemmas/concept/{concept_id}` - A card's lemmas, with the same visibility as `GET /concepts/{id}`
- `POST /api/v1/lemmas` - Create a lemma
- `PUT /api/v1/lemmas/{id}` - Update a lemma
- `DELETE /api/v1/lemmas/{id}` - Delete a lemma
- `POST /api/v1/lemmas/generate` - Queue generation for the caller's concepts (login, quota)

### Lemma Generation
- `POST /api/v1/lemma/generate` - Queue one lemma (login); poll `GET /api/v1/lemma/status/{job_id}`
- `POST /api/v1/lemma/generate-ipa`, `POST /api/v1/lemma/generate-description` (login)

### Concept Images
- `POST /api/v1/concept-image/generate` - Generate image for a concept

### Lemma Audio
- `POST /api/v1/lemma-audio/generate` - Generate audio for a lemma

### Lessons
- `GET /api/v1/lessons` - Get user's lessons
- `POST /api/v1/lessons` - Create a lesson
- `GET /api/v1/lessons/{id}` - Get a specific lesson
- `PATCH /api/v1/lessons/{id}` - Update a lesson

### Course (theory cards)
- `GET /api/v1/course?native_language=&learning_language=` - The learner's board (goose-board steps; `has_card: false` while a card is not generated; `practiced: true` once a practice lesson answered one of the card's questions, a Course path practice stop is done when every made card in it is practiced; cleared only by Reset course, `DELETE /course/progress`)
- `GET /api/v1/course/status?native_language=&learning_language=` - `{has_course, new_generation}`: whether the generation the learner follows (their pin; without progress or a pin the newest ready one, else the latest made one) has at least 20 written cards (`read.MIN_CARDS_FOR_COURSE`). Read only: unlike `GET /course` it pins nothing. The app shows its Vocabulary | Theory switch on it (an older API's 404 counts as no course). `new_generation`: a newer generation than the one they have progress in, once it is ready (20+ written cards, and every card of A1 and of each level they have cards in), else null; the app offers it once and in Settings
- `GET /api/v1/course/cards/{card_id}` - One card (404 until generated; `image_url` null until its image exists)
- Card `content`: `title` (≤ 32, plain text, no backticks), `key` (the learned form(s) at a glance, ≤ 18, may hold a short `=` or `·`, no backticks; absent or null on cards made before Dec 2026: show the title instead), `rule` (≤ 260, 2–3 sentences), `table` (optional, only when forms contrast: `{header: 2–3 cells, rows: 2–4}`, cells ≤ 16), `examples` (2–3 of `{text ≤ 60, translation ≤ 70}`; old cards: 0–2, and a table or examples), `audio`, `words`, `visual`. Title, key, rule and table cells together ≤ 480 characters. The card also carries `name`, `topic` and `category` (the name's first segment). Limits: `api/app/services/course_service/limits.py`
- `POST /api/v1/course/cards/{card_id}/examples/{index}/audio` - `{url}`: the MP3 of the card's example `index` (0-based), spoken from its stored `text` only (no text from the client), made with Google TTS on first ask and stored like lemma clips (`example_audio`, one per language and sentence, shared across cards). 404 for a card the learner cannot open (as `GET /course/cards/{card_id}`) or an index out of range; 422 when the card's learning language has no TTS voice. The app shows a speaker on each example on the back of every card whose learning language has TTS (`has_tts` of `GET /languages`)
- `POST /api/v1/course/review` - A review set of the learner's cards (filters `card_ids`, `topic`, `cefr`, `due_only`; `max_n`), due first. Read only: answers are recorded with the lesson (`theory_exercises`)
- `DELETE /api/v1/course/progress?native_language=&learning_language=` - Start the learner's Course over for the pair (204): their deck rows (every generation, with exercises on them: learned cards, Leitner bins, practice stops) go, and they are pinned to `new_generation` when there is one, else stay on theirs. `&start_new=true`: only when there is one (else 409, nothing changes). Cards and other pairs or users are untouched
- `GET /api/v1/symbols/status?learning_language=` - `{has_symbols}`: whether the language has script characters to learn (a content file exists for it, `symbol_service/content/`; which scripts have decks and how they are made is in `api/app/script_config`). The app shows its Symbols switch on it
- `GET /api/v1/symbols?learning_language=&native_language=` - The symbols board: `{learning_language, handwriting_model, decks: [{key, name, script_code, groups: [{key, kind, symbols: [{key, symbol, romanization, label, trace_only, accept, silent, example: {text, romanization, meaning, mark} | null, in_deck, leitner_bin, graduated, due}]}]}], graduation_bin, review_intervals_hours, review_interval_bin_8_plus_hours}`. `handwriting_model`: the ML Kit Digital Ink tag that reads a drawing in this language, from script_config (null: none, the learner judges); `trace_only`: a piece of joined writing (an Arabic letter's shape inside a word) that a lesson has traced, never drawn from memory; an example's `mark` is the index of the symbol's character in `text`, coloured by the app, else null; `accept`: other characters a drawing may be read as and still count; `meaning`: the example word in the native language when it is a word card (else null); the last three as on `GET /course`. 404 when the language has no symbols
- `POST /api/v1/symbols/audio` - Body `{learning_language, key}`, answers `{url}`: the MP3 of the symbol, spoken from its stored `say` text or its character (no text from the client), made on first ask and stored like example clips (`example_audio`). 404 for an unknown key or a `silent` symbol; 422 when the language has no TTS voice
- `DELETE /api/v1/symbols/progress?learning_language=` - Start the learner's symbols of the language over (204): their `user_symbol_card` rows and the exercises on them go (a symbol another language has too is one card, so it starts over there as well)
- Symbol answers are recorded with the lesson: `POST /lessons/complete` takes `symbol_exercises` (`{language_code, symbol_key, exercise_type: symbol_discovery | symbol_match | symbol_trace | symbol_draw, result, start_time, end_time}`) beside `exercises` and `theory_exercises`, and answers `updated_symbol_cards_count`. A lesson of symbols only is valid (its language is its symbols'). Same Leitner rule as theory cards: a new symbol goes to bin 1, a `symbol_discovery` of a symbol already in the deck is stored but is no result, `practice` leaves the bins alone; items with an unknown key or of another language than the lesson's are left out, the rest is recorded
- `GET /api/v1/admin/course/overview` - Catalog and card coverage per language pair
- Lessons (additive): `LessonGenerateRequest.include_theory`, `NewCardsResponse.theory_cards`, `CompleteLessonRequest.theory_exercises` (and `native_language`, the lesson's own; else the user's), `CompleteLessonResponse.updated_theory_cards_count`. A theory answer the learner may not give (unknown card, no content, another pair or generation, another card's question) is left out with a warning; the rest of the lesson is recorded (200). A `theory_question` answer without `theory_question_id` is a 422. A `practice` lesson's `theory_question` answers (any result) set `practiced_at` on those cards' deck rows (no row is created; bins and next review are left alone).
- Jobs (`crons.yaml`): `course_catalog` and `theory_cards` are off (`enabled: false`) until the Course is settled and are run by hand (the admin's Course tab or the job); both are admin run types (`POST /api/v1/admin/cron-runs` with `filters` `natives`, `languages` (learning), `cefr`, `user_languages` (only pairs some user has; the jobs always) and `model` (`''` all, a model only its catalogs or cards, `missing` only what none made), per pair from a Course row). What the current model made is never made again: there is no remake (`overwrite` is gone). `GET /api/v1/admin/course/overview` rows carry `speakers` (both languages) and `card_models` (made cards per model). The old Course's `/grammar-catalog` routes, jobs and tables are gone; lemma responses no longer carry `grammar_tags` (app builds read it as optional). Theory cards have no image: `image_url` and the content's `visual` are gone (`213_drop_theory_images`), and so is the `theory_images` job.

### Exercises
- `GET /api/v1/exercises` - Get exercises (with filters)
- `POST /api/v1/exercises` - Create an exercise

### User Statistics
- `POST /api/v1/user-lemma-stats/summary` - Summary statistics per language; the word fields follow `filter_config.card_kinds`, `phrases_learning_count` / `phrases_graduated_count` count sentence cards whatever it says
- `POST /api/v1/user-lemma-stats/public/{user_id}/summary` - The same for another user; of `filter_config` only `visible_languages` and `card_kinds` count
- `POST /api/v1/user-lemma-stats/leitner-distribution` - Get Leitner distribution
- `POST /api/v1/user-lemma-stats/exercises-daily` - Get daily practice statistics
- `GET /api/v1/users/leaderboard/learning-words`, `GET /api/v1/users/leaderboard/graduated-words` - Rankings; `subject=words|symbols|phrases|rules` (words: unique words on word cards; the others count cards)
- `GET /api/v1/users/me/trophies`, `GET /api/v1/users/{id}/trophies` - Trophies, each with its `subject`

### Flashcard Export
- `GET /api/v1/flashcard-export/export` - Export flashcards

## Common Query Parameters

Many GET endpoints support filtering via query parameters:

- `topic_ids`: Comma-separated topic IDs
- `language_codes`: Comma-separated language codes
- `levels`: Comma-separated CEFR levels (A1, A2, B1, B2, C1, C2)
- `include_phrases`: Boolean (true/false)
- `include_lemmas`: Boolean (true/false)
- `has_images`: Boolean (true/false)
- `has_audio`: Boolean (true/false)
- `is_complete`: Boolean (true/false)

## Response Formats

### Success Response
```json
{
  "id": 1,
  "field": "value",
  ...
}
```

### Error Response
```json
{
  "detail": "Error message",
  "type": "ErrorType"
}
```

### List Response
```json
[
  {
    "id": 1,
    "field": "value"
  },
  {
    "id": 2,
    "field": "value"
  }
]
```

## Status Codes

- `200 OK` - Successful request
- `201 Created` - Resource created
- `400 Bad Request` - Invalid request
- `401 Unauthorized` - Authentication required
- `403 Forbidden` - Insufficient permissions
- `404 Not Found` - Resource not found
- `409 Conflict` - Resource conflict (e.g., duplicate)
- `422 Unprocessable Entity` - Validation error
- `500 Internal Server Error` - Server error

## Rate Limiting

Implemented in `api/app/core/rate_limit.py` and mounted in `api/app/core/app_factory.py`.

- Default: 300 requests per 60 seconds per authenticated user (`JWT sub`) or IP.
- Tighter caps apply to expensive paths (lemma generate, audio, feedback, exports).
- Counters are in memory, per API process (one Railway replica today).

## CORS

CORS origins come from `CORS_ORIGINS` in `api/app/core/config.py` and are applied in `api/app/core/app_factory.py`. Production forbids a wildcard origin.

## Schema Definitions

Request and response schemas are defined using Pydantic models in `api/app/schemas/`. These ensure:
- Type validation
- Automatic serialization/deserialization
- API documentation generation

## Best Practices

1. **Always check the interactive docs** (`/docs`) for the most up-to-date endpoint information
2. **Use proper HTTP methods**: GET for reads, POST for creates, PATCH for updates, DELETE for deletes
3. **Handle errors gracefully**: Check status codes and parse error responses
4. **Include authentication tokens** for protected endpoints
5. **Use query parameters** for filtering rather than request bodies in GET requests
6. **Validate input** on the frontend before sending requests

## Example Requests

### Sign in
```bash
curl -X POST "http://localhost:8000/api/v1/auth/firebase" \
  -H "Content-Type: application/json" \
  -d '{"id_token": "<Firebase ID token>"}'
```

### Get Dictionary
```bash
curl -X GET "http://localhost:8000/api/v1/dictionary?language_codes=fr,es&topic_ids=1,2" \
  -H "Authorization: Bearer <token>"
```

### Create Concept
```bash
curl -X POST "http://localhost:8000/api/v1/concepts" \
  -H "Authorization: Bearer <token>" \
  -H "Content-Type: application/json" \
  -d '{
    "term": "hello",
    "description": "A greeting",
    "topic_id": 1
  }'
```

## Keeping Documentation Updated

The FastAPI interactive documentation (`/docs` and `/redoc`) is automatically generated from the code and is always up-to-date. This markdown file provides an overview, but for detailed, always-current documentation, use the interactive docs.

