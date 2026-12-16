# Theory Cards (backend) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Course becomes a deck of theory cards: an atomic catalog per language pair, one generated card per bit (image, front and a question bank), reviewed in the word cards' Leitner bins and lessons, served to a game-of-goose board, and shaped for an A7 print.

**Architecture:** New tables (`theory_card`, `theory_question`, `user_theory_card`, `user_course`) beside the old Course tables, which stay untouched for app builds in use. New code in `api/app/services/course_service/`, one router `/course`, three nightly jobs (`course_catalog`, `theory_cards`, `theory_images`) on the existing job and admin-run machinery, and additive fields on the lesson endpoints. The admin's Guides tab becomes Course.

**Tech Stack:** FastAPI, SQLModel, Alembic, PostgreSQL (SQLite in tests), pytest; `call_llm_json` (lfd-llm) in jobs; React/TS admin in learnfromdata.

**Spec:** `docs/superpowers/specs/2026-12-16-theory-cards-design.md`

## Global Constraints

- Python files under `api/app` stay under 600 lines (`make prepush` fails otherwise). One responsibility per file.
- The old Course is not changed: `grammar_*`, `user_grammar*` tables, `/grammar-catalog` routes, and the `grammar_*` jobs' code. Only `crons.yaml` turns jobs off.
- All API changes are additive: an old app request or response is unchanged (new request fields default off/empty).
- LLM calls only through `app.services.llm_service.call_llm_json`, only from jobs. The implementer never runs a job against production and never calls a model directly; tests fake `call_llm_json` with `monkeypatch`.
- Card limits for an A7 card (74 × 105 mm, image on the front), in `course_service/limits.py`: title ≤ 32; rule ≤ 140; table 2–3 columns, 1–3 body rows, cells ≤ 14; examples 1–2, text ≤ 45, translation ≤ 55; table XOR examples; front text ≤ 300 characters; visual ≤ 200; 3–12 questions; printable: mcq prompt ≤ 70 with choices ≤ 24, close prompt ≤ 70 with sentence ≤ 45; 2 print questions.
- Catalog: about 400 atomic bits per pair (`count` 400, the existing 80% slack), the 8 existing categories, intro as the first A1 cards.
- Images: the word cards' static image prompt (`image_service.prompting.build_image_static_user_prefix()`), the image model through `get_llm().image(...)`, WebP, `/assets/theory/{card_id}/{model segment}.webp`.
- Leitner: the same rule and `platform_config` intervals as word cards.
- Theory cards in review lessons: `max(1, (max_n or 10) // 7)`.
- Work lands on `development`. Run `make api-test` before pushing; push only when it passes.
- Tests: `cd api && .venv/bin/python -m pytest tests/course -q` while iterating; new tests live in `api/tests/course/` (a package with `__init__.py`, like `tests/lessons`).

## Review Focus

- A card regenerated after learners answered it: old questions are retired, not deleted; exercises keep pointing at them; the picker never serves a retired question. Test in Task 5 and Task 9.
- `POST /lessons/complete` retried with the same `client_lesson_id`: theory bins advance once. Test in Task 11.
- Deleting an account, or one language's progress, with theory exercises present: no foreign-key failure, theory rows gone. Test in Task 1.
- A card that fails validation twice stays empty, the job goes on to the next card, the board shows `has_card: false` and `GET /course/cards/{id}` answers 404. A card without an image yet is served with `image_url: null`. Tests in Task 6, Task 7 and Task 10.
- A learner on generation 1 when generation 2 appears keeps generation 1's board and progress; a new learner gets generation 2. Test in Task 10.

---

## File structure

```text
api/app/models/theory_card.py           TheoryCard (catalog row + card content)
api/app/models/theory_question.py       TheoryQuestion (a card's bank, retired not deleted)
api/app/models/user_theory_card.py      UserTheoryCard (deck + Leitner)
api/app/models/user_course.py           UserCourse (generation pin per pair)
api/alembic/versions/208_theory_cards.py
api/app/schemas/course.py               content schema, API schemas
api/app/services/course_service/
  limits.py           the numbers above
  naming.py           card_category(name), card_topic(name)
  content.py          parse_card_content, front_chars, CardContentError
  printable.py        is_printable, print_questions
  catalog_prompt.py   catalog prompt + repair prompt
  catalog_store.py    store_generation, latest_generation
  queue.py            catalog_pairs, card_candidates, course_coverage
  vocabulary.py       level_words
  card_prompt.py      card_neighbours, build_theory_card_prompt, repair_suffix
  card_validate.py    validate_card_payload, ValidCard
  card_store.py       store_card
  card_generate.py    generate_card, CardGenerationError
  image.py            theory_image_prompt, theory_image_path, generate_card_image, image_url
  question_pick.py    answer_stats, pick_question
  pin.py              course_generation
  read.py             board, card_response, review_cards, lesson_theory_cards
  review.py           record_theory_exercises
api/app/crons/jobs/course_catalog.py
api/app/crons/jobs/theory_cards.py
api/app/crons/jobs/theory_images.py
api/app/api/v1/endpoints/course.py
api/app/api/v1/endpoints/admin_course.py
```

Modified: `models/models.py`, `models/exercise.py`, `models/enums.py`, `services/srs_service.py`, `services/user_service/destructive.py`, `services/grammar_catalog_service/quiz.py`, `services/grammar_catalog_service/quiz_prompt.py`, `services/lesson_service/completion.py`, `schemas/lesson.py`, `schemas/filter.py`, `schemas/lemma.py`, `api/v1/endpoints/lessons.py`, `api/v1/__init__.py`, `crons/runner.py`, `crons/crons.yaml`, `services/admin_cron_run_service/service.py`, `schemas/admin/cron_runs.py`, `tests/test_route_contracts.py`, docs.

---

### Task 1: Tables, migration, deletion

**Files:**
- Create: `api/app/models/theory_card.py`, `theory_question.py`, `user_theory_card.py`, `user_course.py`, `api/alembic/versions/208_theory_cards.py`, `api/tests/course/__init__.py`, `api/tests/course/test_course_tables.py`
- Modify: `api/app/models/exercise.py`, `api/app/models/models.py`, `api/app/services/user_service/destructive.py`

**Interfaces:**
- Produces:
  - `TheoryCard` (`theory_card`): `id`, `native_language_code`, `learning_language_code` (FK `languages.code`, max 2, indexed), `generation: int`, `step: int`, `name: str`, `cefr: str` (max 4), `scope: str`, `example: str`, `catalog_llm_model: str` (max 128), `time_inserted: datetime`, `content: Optional[dict]` (JSON, None until made), `card_llm_model: Optional[str]`, `card_time_inserted: Optional[datetime]`, `image_path: Optional[str]` (max 255), `image_mtime: Optional[int]`, `image_model: Optional[str]` (max 64). Unique (`native_language_code`, `learning_language_code`, `generation`, `name`) as `uq_theory_card_pair_generation_name`.
  - `TheoryQuestion` (`theory_question`): `id`, `theory_card_id` (FK, indexed, ondelete cascade), `slug` (max 128), `type` (max 16: mcq/match/order/close), `kind` (max 16: theory/practice), `prompt`, `explain` (default ""), `payload: dict` (JSON), `printable: bool = False`, `sort_order: int = 0`, `llm_model` (max 128), `time_inserted`, `retired_at: Optional[datetime]`.
  - `UserTheoryCard` (`user_theory_card`): `id`, `user_id` (FK, indexed), `theory_card_id` (FK, indexed), `created_time`, `last_review_time`, `leitner_bin: int = 0`, `next_review_at` (indexed), `graduated_at`. Unique (`user_id`, `theory_card_id`).
  - `UserCourse` (`user_course`): `id`, `user_id` (FK), `native_language_code`, `learning_language_code`, `generation: int`, `time_inserted`. Unique (`user_id`, `native_language_code`, `learning_language_code`).
  - `Exercise.user_theory_card_id: Optional[int]` (FK `user_theory_card.id`), `Exercise.theory_question_id: Optional[int]` (FK `theory_question.id`).
  - All four re-exported from `app/models/models.py`.

- [ ] **Step 1: Write the failing tests** in `test_course_tables.py`:
  - `test_theory_tables_round_trip`: insert a card with `content={"title": "x"}`, two questions (one with `retired_at` set), a `UserTheoryCard` (bin 2), a `UserCourse`, a `Lesson` and an `Exercise` with both new ids; read them back; assert the unique constraint on (pair, generation, name) raises `IntegrityError` on a duplicate.
  - `test_delete_account_removes_theory_progress`: build the same rows for a user, then call `delete_user_account(session, user_id)` and, on a second user, `delete_all_user_data_keep_account(session, user_id)`. Assert no `UserTheoryCard`, `UserCourse` or `Exercise` rows are left for either user, while `TheoryCard` and `TheoryQuestion` remain.
  - `test_delete_language_progress_removes_theory_cards_of_that_language`: theory progress in `it` and `es`; `delete_user_lemma_progress_for_language(...)` for `it` removes the `it` card's `UserTheoryCard` and its exercises and keeps the `es` ones.
- [ ] **Step 2: Run** `cd api && .venv/bin/python -m pytest tests/course/test_course_tables.py -q`. Expected: FAIL (import errors).
- [ ] **Step 3: Add the models and the `Exercise` columns**, and register them in `models.py`.
- [ ] **Step 4: Write migration `208_theory_cards`** (`down_revision = "207_language_speakers"`): create the four tables with their constraints and indexes, add the two `exercise` columns with their foreign keys; downgrade drops them in reverse order.
- [ ] **Step 5: Update `destructive.py`:**
  - `_delete_learning_history` (used by `delete_user_account` and `delete_all_user_data_keep_account`): after the exercises, delete the user's `user_theory_card` and `user_course` rows.
  - `delete_user_lemma_progress_for_language`: also delete the `user_theory_card` rows whose card's `learning_language_code` is that language, their exercises first.
- [ ] **Step 6: Run the tests again, plus** `tests/test_delete_user_account.py tests/test_delete_user_lemma_progress.py tests/test_fresh_imports.py`. Expected: PASS.
- [ ] **Step 7: Commit:** `git add` the files listed above and `git commit -m "Theory cards: tables (card, question bank, deck, generation pin) and exercises on them"`.

---

### Task 2: Card content, limits, printable questions

**Files:**
- Create: `course_service/__init__.py`, `limits.py`, `naming.py`, `content.py`, `printable.py`, `api/app/schemas/course.py`, `api/tests/course/test_card_content.py`

**Interfaces:**
- Produces:
  - `limits.py`: `TITLE_MAX = 32`, `RULE_MAX = 140`, `TABLE_COLUMNS = (2, 3)`, `TABLE_ROWS_MAX = 3`, `TABLE_CELL_MAX = 14`, `EXAMPLES = (1, 2)`, `EXAMPLE_TEXT_MAX = 45`, `EXAMPLE_TRANSLATION_MAX = 55`, `FRONT_CHARS_MAX = 300`, `VISUAL_MAX = 200`, `QUESTIONS = (3, 12)`, `PRINT_PROMPT_MAX = 70`, `PRINT_CHOICE_MAX = 24`, `PRINT_SENTENCE_MAX = 45`, `PRINT_QUESTIONS = 2`.
  - `schemas/course.py`: `TheoryExample(text: str, translation: str)`, `TheoryTable(header: list[str], rows: list[list[str]])`, `TheoryCardContent(title: str, rule: str, table: Optional[TheoryTable] = None, examples: list[TheoryExample] = [], audio: bool = False, words: list[str] = [], visual: str)`.
  - `naming.py`: `card_category(name: str) -> str` (first segment), `card_topic(name: str) -> str` (first two segments).
  - `content.py`: `class CardContentError(ValueError)` with `problems: list[str]`; `front_chars(content: TheoryCardContent) -> int` (title + rule + header + cells + example texts and translations; not `visual` or `words`); `parse_card_content(data: object) -> TheoryCardContent`.
  - `printable.py`: `is_printable(question: Mapping[str, Any]) -> bool` (on a parsed question dict, payload keys inline); `print_questions(questions: Sequence[TheoryQuestion]) -> list[TheoryQuestion]`.

- [ ] **Step 1: Write the failing tests:**
  - `test_parse_valid_table_card` and `test_parse_valid_examples_card` return `TheoryCardContent`.
  - `test_parse_reports_every_problem`: title of 33 characters, rule of 141, a table with 4 rows and a 15-character cell, no `visual`. Expect `CardContentError` whose `problems` contain all five (assert each by a substring: `"title"`, `"rule"`, `"rows"`, `"cell"`, `"visual"`).
  - `test_table_xor_examples`: neither → a problem containing `"table or examples"`; both → the same.
  - `test_examples_count_and_length`: 0 examples and no table → problem; 3 examples → problem; a 46-character text → problem; a 201-character `visual` → problem.
  - `test_front_too_long`: a card within every field limit whose `front_chars` is 301 → problem containing `"300"`.
  - `test_is_printable`: mcq with prompt 70 and choices 24 → True; prompt 71 → False; close with a 46-character sentence → False; match and order → False.
  - `test_print_questions_theory_then_practice`: from 5 printable, non-retired questions of mixed kind and type, returns 2: first a `theory` one, then a `practice` one (a `close` before an mcq). Retired and unprintable ones are never returned; fewer printable → fewer returned.
  - `test_naming`: `card_topic("morphology.article.definite") == "morphology.article"`, `card_category(...) == "morphology"`.
- [ ] **Step 2: Run** `pytest tests/course/test_card_content.py -q`. Expected: FAIL.
- [ ] **Step 3: Implement.** `parse_card_content` collects every problem before raising, so the repair prompt can list them all. Problem texts name the field and the limit, e.g. `"rule is 151 characters (at most 140)"`.
- [ ] **Step 4: Run the tests.** Expected: PASS.
- [ ] **Step 5: Commit:** "Theory cards: content schema, limits for an A7 card, printable questions".

---

### Task 3: Course catalog: prompt, generation, job

**Files:**
- Create: `catalog_prompt.py`, `catalog_store.py`, `queue.py` (catalog part), `api/app/crons/jobs/course_catalog.py`, `api/tests/course/test_course_catalog.py`
- Modify: `api/app/crons/runner.py`, `api/app/crons/crons.yaml`

**Interfaces:**
- Consumes: `grammar_catalog_service.yaml_io.features_from_llm_payload`, `catalog_entries_from_features(features, *, count, source) -> list[(step, name, description, example, cefr)]`; `pair.GrammarPair`, `list_user_language_pairs`, `rank_pairs_by_busyness`, `parse_grammar_pair_stem`; `ai_model_service.current_model("text")`.
- Produces:
  - `build_course_catalog_prompt(*, native_name, learning_name, native_code, learning_code, count: int) -> str`
  - `build_course_catalog_repair_prompt(*, native_name, learning_name, native_code, learning_code, error: str, existing_names: list[str], count: int) -> str`
  - `store_generation(session, *, native: str, learning: str, entries: list[tuple[int, str, str, str, str]], llm_model: str) -> int`: makes the next generation (max + 1, or 1); a row's `scope` is the entry's description.
  - `latest_generation(session, *, native: str, learning: str) -> Optional[int]`
  - `queue.catalog_pairs(session, *, natives=(), learnings=(), older: bool = False) -> list[GrammarPair]`: user language pairs, busiest first. Pairs without a generation come first; with `older`, then those whose latest generation's `catalog_llm_model` is not `current_model("text")`.
  - `course_catalog.run_catalog_job(*, pairs=None, native=None, learning=None, count=400, max_pairs=1, older=False, dry_run=False) -> int` (exit code) and `main()`; the job id is `course_catalog`.

- [ ] **Step 1: Write the failing tests:**
  - `test_catalog_prompt_sizes_atomic_bits`: the prompt contains `"one card"`, `"atomic"`, the limits `"140"` and `"3 rows"`, `"introduction"` (intro as cards), `"400 to 480"` for `count=400`, and the JSON key `"features"`. It contains neither `"350 words"` nor `"reading"`.
  - `test_job_stores_a_generation`: with a fake `call_llm_json` returning 400 valid features over all levels, one run for `en-it` stores 400 `TheoryCard` rows with `generation == 1`, steps 1..400, `scope` equal to the descriptions, `catalog_llm_model` equal to the current model, and `content` None.
  - `test_job_skips_a_pair_with_a_generation`: a second run makes nothing; with `older=True` and a different current model, it makes generation 2 and leaves generation 1's rows.
  - `test_job_repairs_once`: a first answer missing C2 is rejected, the repair prompt is called once, and the merged catalog is stored.
  - `test_catalog_pairs_order`: two user pairs, the busier one first; a pair with a generation is left out unless `older`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write `catalog_prompt.py`.** Start from `grammar_catalog_service/generate_prompt.py`, with these changes:
  - unit: "one card: one atomic bit (one fact, one form, or one contrast) the learner can state in at most 140 characters, shown with a table of at most 3 rows and 3 columns or 1–2 short examples, beside a picture";
  - a subject that needs more is split into several cards of one topic (shared first two name segments): a paradigm by person or by form, a contrast into its cases; this is why a course has about 400 cards, not 100;
  - the 3–5 introduction lessons become introduction cards, each one fact with something to ask;
  - `description` is the card's exact scope (which forms, which rule), at most 160 characters;
  - size `count` to `count + count // 5`;
  - same levels, categories, order rules and JSON shape (`{"features": [...]}`).
- [ ] **Step 4: Write `catalog_store.py`, the catalog part of `queue.py`, and the job.** The job mirrors `crons/jobs/grammar_catalog.py`:
  - `call_llm_json(feature="course_catalog", max_output_tokens=32768, slow=True, log_context=f"course_catalog:{stem}")`;
  - one repair attempt;
  - `set_run_summary` with pairs made and skipped;
  - a commit per pair.

  No YAML file is written.
- [ ] **Step 5: Register `course_catalog`** in `runner.py`. In `crons.yaml`, add `course_catalog` at `"0 2 * * *"` with `params: {pairs: null, native: null, learning: null, count: 400, max_pairs: 1, older: false, dry_run: false}`, and set `grammar_catalog` to `enabled: false`.
- [ ] **Step 6: Run the tests, plus** `tests/test_cron_runner.py`. Expected: PASS.
- [ ] **Step 7: Commit:** "Course catalog: atomic bits per pair, its prompt and nightly job".

---

### Task 4: Level vocabulary

**Files:**
- Create: `vocabulary.py`, `api/tests/course/test_level_words.py`

**Interfaces:**
- Consumes: `lemma_service.script.build_default_script_text_subquery`; public topics named `"{LEVEL}.{n} Vocab"`.
- Produces: `level_words(session, *, learning_code: str, cefr: str, own: int = 200, below: int = 100) -> list[str]`. Returns the default-script texts of the learning language's lemmas in the public topics of `cefr` (in topic number order, so 2 before 10, and concept order within a topic), up to `own`. Then those of the levels below, nearest level first, up to `below` more. No duplicates.

- [ ] **Step 1: Write the failing tests:**
  - `test_level_words_order_and_caps`: public topics `A1.1 Vocab` (words a, b), `A1.2 Vocab` (c), `A1.10 Vocab` (d), `A2.1 Vocab` (e, f). Then `level_words(..., cefr="A2", own=1, below=3)` returns `["e", "a", "b", "c"]` (one A2 word, then A1 in topic order, with 1.2 before 1.10), and `cefr="A1"` returns `["a", "b", "c", "d"]`.
  - `test_level_words_ignores_private_topics_and_other_languages`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** (one query per level; topic number parsed from the name).
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit:** "Course: the words of a level's preset decks, for card examples".

---

### Task 5: Card prompt, validation, generation

**Files:**
- Create: `card_prompt.py`, `card_validate.py`, `card_store.py`, `card_generate.py`, `api/tests/course/test_card_generate.py`
- Modify: `grammar_catalog_service/quiz.py` (rename `_parse_question` to public `parse_question`, keeping `_parse_question = parse_question`), `grammar_catalog_service/quiz_prompt.py` (public aliases `QUESTION_TYPES_TEXT = _TYPES_WITH_CLOSE`, `FAIR_TEXT = _FAIR`, `THEORY_TEXT = _THEORY`, `PRACTICE_TEXT = _PRACTICE`)

**Interfaces:**
- Consumes: Task 2 (`parse_card_content`, `CardContentError`, `is_printable`, limits); Task 4 `level_words`; `quiz.parse_question(item, *, max_chapter, seen_ids)`; `quiz_store.payload_from_question`.
- Produces:
  - `CardNeighbours(before: list[TheoryCard], after: list[TheoryCard])`; `card_neighbours(session, card) -> CardNeighbours`: up to 3 cards of the same topic before and after the card in the same generation, plus the direct previous and next step.
  - `build_theory_card_prompt(*, card: TheoryCard, neighbours: CardNeighbours, words: list[str], native_name: str, learning_name: str) -> str`
  - `repair_suffix(problems: list[str]) -> str`
  - `ValidCard(content: TheoryCardContent, questions: list[dict])` (each question dict has `printable`); `validate_card_payload(data: object) -> ValidCard` raises `CardContentError`.
  - `store_card(session, card: TheoryCard, valid: ValidCard, *, llm_model: str) -> None`
  - `class CardGenerationError(Exception)` with `problems`; `generate_card(session, card: TheoryCard) -> dict` (usage).

- [ ] **Step 1: Write the failing tests:**
  - `test_prompt_carries_scope_neighbours_words_and_limits`: it contains the card's scope and example, the neighbour names, the words passed in, `"140"`, `"300"`, `"12"` and `"visual"`. It asks for the front in N and examples in T, for `"questions"`, and for no `"chapter"`.
  - `test_validate_good_payload`: 5 valid questions → `ValidCard` with 5 questions, each with `printable` set.
  - `test_validate_drops_broken_questions_and_requires_three`: 4 questions, 2 broken (an mcq without `correct_id`, a duplicate id) → `CardContentError` with a problem containing `"at least 3"`.
  - `test_validate_caps_questions_at_12`: 15 valid questions → 12 kept.
  - `test_generate_retries_once_with_problems`: a fake LLM first returns a 200-character rule, then a valid card. The second prompt contains the problem text, the card's `content` is stored, and `card_llm_model` is set.
  - `test_generate_fails_after_two_bad_answers`: `CardGenerationError`; the card's `content` is still None and no questions are stored.
  - `test_regenerate_retires_old_questions`: generate twice. The first set has `retired_at` set and still exists, the second is active, and an `Exercise` pointing at a retired question still loads.
  - `test_new_visual_drops_the_image`: a card with `image_path` set, regenerated with a different `visual`, has `image_path`, `image_mtime` and `image_model` None; with the same `visual` they stay.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write `card_prompt.py`.** The prompt states:
  - the pair; the card's name, level, scope and example; its neighbours ("build on these, leave those to their cards");
  - the front's fields and every limit from `limits.py`, interpolated: the rule in N, telling what to do (not what the topic is); table or examples, not both; examples in T with N translations, built from the given words where the rule allows; `audio` true for sound cards;
  - `words`: the T words the card uses, as dictionary forms;
  - `visual`: in English, at most 200 characters, a concrete scene a photo can show (the first example's situation, or one where the rule is used): people, objects, places; no text, letters, signs or speech bubbles, and nothing abstract;
  - questions: "as many distinct questions as this bit supports: 3 for a single fact, up to 12 for a contrast with several forms; never two questions on the same claim", using `QUESTION_TYPES_TEXT`, `FAIR_TEXT`, `THEORY_TEXT`, `PRACTICE_TEXT`; each question stands alone (the rule is on the other side of the card); a mix of theory and practice, practice in the majority when the rule can be applied;
  - the JSON shape: `{"title", "rule", "table": {"header", "rows"} | null, "examples": [{"text", "translation"}], "audio", "words", "visual", "questions": [...]}` with the question shapes of `quiz_prompt._json_shape` minus `chapter`.

  `repair_suffix` lists the problems and asks for the whole card again.
- [ ] **Step 4: Write `card_validate.py`:** `parse_card_content` on the front fields. Each question gets `chapter = 0` and goes through `parse_question(..., max_chapter=0)`; at most 12 are kept. Fewer than 3 valid questions is a problem. Front and question problems are reported together.
- [ ] **Step 5: Write `card_store.py`:** set `content` (`model_dump()`), `card_llm_model` and `card_time_inserted`; when the stored `visual` differs from the new one, clear `image_path`, `image_mtime` and `image_model`; set `retired_at` on the card's active questions; insert the new ones (`slug` = the question id, `payload` = `payload_from_question(q)`, `printable`, `sort_order` = position, `llm_model`). Never delete a question.
- [ ] **Step 6: Write `card_generate.py`:**
  - inputs: `card_neighbours`, `level_words(learning_code=card.learning_language_code, cefr=card.cefr)`, and the language names from the `languages` table;
  - the call: `call_llm_json(feature="theory_card", max_output_tokens=8192, log_context=f"theory_card:{card.id}")`;
  - on `CardContentError`, one retry with `repair_suffix`; a second failure raises `CardGenerationError` before anything is stored;
  - the model is `current_model("text")`; usage of both calls is summed.
- [ ] **Step 7: Run the tests, plus** `tests/test_grammar_article_quiz.py`. Expected: PASS.
- [ ] **Step 8: Commit:** "Theory cards: the card prompt (front, visual and question bank), its checks and storage".

---

### Task 6: Card queue, nightly job, admin runs and overview

**Files:**
- Create: `api/app/crons/jobs/theory_cards.py`, `api/app/api/v1/endpoints/admin_course.py`, `api/tests/course/test_theory_cards_job.py`, `api/tests/course/test_admin_course.py`
- Modify: `queue.py`, `crons/runner.py`, `crons/crons.yaml`, `services/admin_cron_run_service/service.py`, `schemas/admin/cron_runs.py`, `api/v1/__init__.py`, `schemas/course.py`

**Interfaces:**
- Consumes: Task 3 `catalog_pairs`, `latest_generation`; Task 5 `generate_card`, `CardGenerationError`.
- Produces:
  - `CardState = Literal["current", "older", "missing"]`; `card_state(card: TheoryCard, model: str) -> CardState`.
  - `card_candidates(session, *, natives=(), learnings=(), cefr=(), overwrite: bool = False) -> list[int]`: cards of each user pair's latest generation. Missing cards first, then older ones (with `overwrite`, current ones last). Within each state: lower CEFR first, then the pairs taking turns busiest first, then by step.
  - `CourseCoverageRow(stem: str, native: str, learning: str, cefr: str, generation: int, catalog_llm_model: str, total: int, current: int, older: int, missing: int, images: int, users: int)` (`images`: cards with content and an image); `course_coverage(session) -> list[CourseCoverageRow]` (latest generation per pair; pairs with users but no generation get one row with `cefr=""`, `total=0`).
  - `theory_cards.run_cards_job(*, ids: list[int] | None = None, pairs=None, native=None, learning=None, max_cards: int = 100, overwrite: bool = False) -> int` and `main()`; the job id is `theory_cards`.
  - `GET /api/v1/admin/course/overview` → `CourseOverviewResponse(rows: list[CourseCoverageRow], text_model: str)`, admin only (the same dependency as the other admin routes).
  - Admin run job types `course_catalog` (candidates: `catalog_pairs(older=True)` stems) and `theory_cards` (candidates: `card_candidates` under the run's natives, languages and CEFR filters).

- [ ] **Step 1: Write the failing tests:**
  - `test_candidates_order`: two pairs and levels, with missing and older cards, give the order described above; cards of an older generation and of pairs nobody learns are never listed.
  - `test_job_makes_cards_and_survives_a_failure`: 3 candidates. The fake LLM fails twice on the second and succeeds on the others. Exit code 0, cards 1 and 3 have content, card 2 has none, and the run summary says `made 2, failed 1`.
  - `test_job_respects_ids_and_max`.
  - `test_admin_overview`: counts per pair and level; 403 without admin.
  - `test_admin_run_types`: `POST /api/v1/admin/cron-runs` (the route in `admin_cards.py`, as `tests/test_admin_cron_runs.py` calls it) with job type `theory_cards`, and with `course_catalog`, is accepted and lists the expected candidates.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement the queue functions, the job** (a commit per card; on `CardGenerationError` log the problems, count it as failed and continue), **the admin route and the run types.** Register `theory_cards` in `runner.py`. In `crons.yaml`:
  - add `theory_cards` at `"0 3 * * *"` with `params: {pairs: null, native: null, learning: null, max_cards: 100, overwrite: false}`;
  - set `grammar_articles` and `grammar_article_quiz` to `enabled: false` (old generations keep what they have);
  - update the header comment to describe the Course jobs.
- [ ] **Step 4: Run the tests, plus** `tests/test_admin_cron_runs.py tests/test_cron_runner.py`. Expected: PASS.
- [ ] **Step 5: Commit:** "Theory cards: work queue, nightly job, admin runs and the Course overview".

---

### Task 7: Card images

**Files:**
- Create: `course_service/image.py`, `api/app/crons/jobs/theory_images.py`, `api/tests/course/test_theory_images.py`
- Modify: `queue.py`, `crons/runner.py`, `crons/crons.yaml`, `services/admin_cron_run_service/service.py`, `schemas/admin/cron_runs.py`

**Interfaces:**
- Consumes: `image_service.prompting.build_image_static_user_prefix()`; `app.core.llm.get_llm().image(prompt, feature="theory_image", size="1024x1024")` and `image_service.service.concept_image_webp(bytes)`, as `generate_concept_image` uses them; `object_storage.object_storage_enabled()`, `put_public_bytes(asset_path, data, content_type)`; `image_service.versions.local_asset_file(asset_path)`, `model_path_segment(model)`; `object_storage.public_asset_url(asset_path, version=mtime)`; `current_model("image")`.
- Produces:
  - `theory_image_prompt(content: TheoryCardContent) -> str`: the static prefix, then `"\n\n---\n\nScene to show:\n\n"` and `content.visual`.
  - `theory_image_path(card_id: int, model: str) -> str`: `/assets/theory/{card_id}/{model_path_segment(model)}.webp`.
  - `generate_card_image(session, card: TheoryCard) -> dict` (usage): makes, stores and records the image (`image_path`, `image_mtime` as epoch seconds, `image_model`). Raises `ValueError` for a card without content.
  - `image_url(card: TheoryCard) -> Optional[str]`.
  - `queue.image_candidates(session, *, natives=(), learnings=(), cefr=(), rerun: bool = False) -> list[int]`: cards with content in each user pair's latest generation, without an image first, then (with `rerun`) those whose `image_model` isn't the current one. Same order as `card_candidates`.
  - `theory_images.run_images_job(*, ids: list[int] | None = None, pairs=None, native=None, learning=None, max_images: int = 100, rerun: bool = False) -> int` and `main()`; the job id is `theory_images`. Admin run job type `theory_images` (candidates: `image_candidates`).

- [ ] **Step 1: Write the failing tests:**
  - `test_image_prompt_is_the_word_card_prompt_with_the_visual`: it starts with `build_image_static_user_prefix()`, ends with the visual, and contains `"NO TEXT"`.
  - `test_generate_card_image_stores_and_records`: with a fake image client returning PNG bytes and object storage off, the WebP file exists at `local_asset_file(theory_image_path(card.id, model))`, the card's three image fields are set, and `image_url(card)` contains the path and `v=`.
  - `test_generate_card_image_uses_object_storage`: with storage on (monkeypatched), `put_public_bytes` is called with the path and `"image/webp"`, and no local file is written.
  - `test_image_candidates`: cards without content are never listed; missing images come before older ones, and older ones only with `rerun`.
  - `test_images_job_survives_a_failure`: 3 candidates, the second one's image call raises. Exit code 0, cards 1 and 3 get images, and the run summary says `made 2, failed 1`.
  - `test_admin_run_type_theory_images`: `POST /api/v1/admin/cron-runs` with `theory_images` is accepted.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** `image.py`, the queue function, and the job (a commit per card; a failed image is logged, counted and skipped). Register `theory_images` in `runner.py`, add it to `crons.yaml` at `"30 4 * * *"` with `params: {pairs: null, native: null, learning: null, max_images: 100, rerun: false}`, and add the admin run type.
- [ ] **Step 4: Run the tests, plus** `tests/test_admin_cron_runs.py tests/test_image_prompt.py`. Expected: PASS.
- [ ] **Step 5: Commit:** "Theory cards: an image per card from its visual, with its nightly job".

---

### Task 8: One Leitner rule for word and theory cards

**Files:**
- Modify: `api/app/services/srs_service.py`
- Create: `api/tests/course/test_theory_srs.py`

**Interfaces:**
- Produces:
  - `class LeitnerProgress(Protocol)`: `leitner_bin: int`, `last_review_time: Optional[datetime]`, `next_review_at: Optional[datetime]`, `graduated_at: Optional[datetime]`.
  - `apply_leitner(progress: LeitnerProgress, results: Sequence[str], end_time: datetime, *, is_new: bool) -> None`: today's rule. New: bin 1. A review before `next_review_at`: no change. Any fail: `max(1, bin - 2)`. A hint: same bin. All success: `bin + 1`. Graduation and the interval as today.
  - `update_srs_for_theory_card(session, user_card: UserTheoryCard, lesson_id: int, lesson_exercises: list[Exercise]) -> None`: `is_new` when `leitner_bin == 0` and the card has no exercises in an earlier lesson.
  - `update_srs_for_lesson_script` keeps its signature and behaviour, calling `apply_leitner`.

- [ ] **Step 1: Write the failing tests** with the platform config defaults:
  - `test_new_theory_card_goes_to_bin_1`;
  - `test_success_moves_up_and_sets_interval`;
  - `test_fail_drops_two_bins_not_below_1`;
  - `test_hint_keeps_bin`;
  - `test_early_review_changes_nothing`;
  - `test_graduation_sets_graduated_at_once`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Extract `apply_leitner`** from `update_srs_for_lesson_script` and add `update_srs_for_theory_card`.
- [ ] **Step 4: Run the tests, plus** `tests/lessons -q` (word card behaviour unchanged). Expected: PASS.
- [ ] **Step 5: Commit:** "SRS: one Leitner rule for word cards and theory cards".

---

### Task 9: Which question goes on the back

**Files:**
- Create: `question_pick.py`, `api/tests/course/test_question_pick.py`

**Interfaces:**
- Produces:
  - `AnswerStat(question_id: int, last_answered_at: datetime, last_succeeded: bool)` (frozen dataclass).
  - `answer_stats(session, user_theory_card_id: int) -> tuple[dict[int, AnswerStat], Optional[int]]`: built from `Exercise` rows with `theory_question_id`; the second value is the most recently answered question's id.
  - `pick_question(questions: Sequence[TheoryQuestion], stats: Mapping[int, AnswerStat], *, leitner_bin: int, last_question_id: Optional[int], rng: random.Random) -> Optional[TheoryQuestion]`.

- [ ] **Step 1: Write the failing tests:**
  - `test_retired_never_picked`;
  - `test_unseen_before_seen` (random among unseen, deterministic with `random.Random(0)`);
  - `test_failed_before_succeeded_then_oldest`;
  - `test_kind_follows_bin`: bin ≤ 2 prefers theory, bin ≥ 3 prefers practice, and the other kind is used when the preferred one has no questions;
  - `test_not_twice_in_a_row` (unless it is the only active question);
  - `test_no_questions_returns_none`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** The active questions are the non-retired ones, without `last_question_id` when there are others. The pool is those of the preferred kind, or all of them when that kind has none. Pick in order: a random unseen question; else the failed ones, oldest answer first; else the oldest answered.
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit:** "Theory cards: pick the question for the back".

---

### Task 10: Course API: board, card, review set

**Files:**
- Create: `pin.py`, `read.py`, `api/app/api/v1/endpoints/course.py`, `api/tests/course/test_course_api.py`
- Modify: `schemas/course.py`, `api/v1/__init__.py`, `api/tests/test_route_contracts.py`

**Interfaces:**
- Consumes: Task 9 `answer_stats`, `pick_question`; Task 2 `card_topic`, `card_category`.
- Produces:
  - `course_generation(session, *, user_id: int, native: str, learning: str) -> Optional[int]`: the user's `UserCourse` pin. Without one, the pin is created at the latest generation with at least one card that has content; with no such generation, None and no pin.
  - Schemas:
    - `TheoryQuestionResponse(id, type, kind, prompt, explain, payload: dict)`
    - `TheoryCardResponse(id, name, topic, category, cefr, step, image_url: Optional[str], content: TheoryCardContent, question: Optional[TheoryQuestionResponse], face_first: Literal["rule", "question"], leitner_bin: int, graduated: bool)`
    - `CourseStep(id, name, topic, category, cefr, step, title: str, image_url: Optional[str], has_card: bool, in_deck: bool, leitner_bin: int, graduated: bool, due: bool)`
    - `CourseBoardResponse(native_language: str, learning_language: str, generation: Optional[int], steps: list[CourseStep])`
    - `CourseReviewRequest(native_language: str, learning_language: str, card_ids: list[int] = [], topic: Optional[str] = None, cefr: Optional[str] = None, due_only: bool = False, max_n: int = Field(10, ge=1, le=30))`
  - `read.board(session, *, user_id, native, learning, now: datetime) -> CourseBoardResponse`: `title` is `content.title`, falling back to the name's last segment.
  - `read.card_response(session, *, user_id, card: TheoryCard, rng: random.Random) -> TheoryCardResponse`: `face_first` is `"rule"` when the card isn't in the deck (`leitner_bin == 0` or no row), `"question"` otherwise.
  - `read.review_cards(session, *, user_id, request: CourseReviewRequest, now, rng) -> list[TheoryCardResponse]`: cards with content in the pinned generation, filtered by ids, topic, CEFR, and due (in the deck with `next_review_at <= now`); due ones by `next_review_at`, else by step; at most `max_n`.
  - Routes (current user): `GET /api/v1/course?native_language=&learning_language=` → `CourseBoardResponse`; `GET /api/v1/course/cards/{card_id}` → `TheoryCardResponse` (404 for an unknown card, a card without content, or a card outside the user's pinned generation); `POST /api/v1/course/review` → `list[TheoryCardResponse]`.

- [ ] **Step 1: Write the failing tests:**
  - `test_board_states`: three cards (no content; content, not in the deck; in the deck at bin 3 and due) give the expected `has_card`, `in_deck`, `leitner_bin`, `due` and `title`.
  - `test_board_without_a_course`: `generation` None, `steps` empty.
  - `test_card_face_first`: `"rule"` for a new card, `"question"` for one in the deck; the question is never retired.
  - `test_card_404_when_not_ready`; `test_card_without_image_has_null_image_url`.
  - `test_pin_keeps_generation`: a user pinned on generation 1 still gets generation 1's board after generation 2 is stored; a new user gets generation 2.
  - `test_review_filters`: by topic, by CEFR, `due_only`, and `max_n`.
  - Route contracts: add the three routes to `EXPECTED_ROUTE_METHODS`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** `pin.py`, `read.py` and the router (thin: parse, call `read`, return), and include the router.
- [ ] **Step 4: Run the tests, plus** `tests/test_route_contracts.py`. Expected: PASS.
- [ ] **Step 5: Commit:** "Course API: the board, a card, a review set".

---

### Task 11: Theory cards in lessons

**Files:**
- Create: `review.py`, `api/tests/course/test_lessons_with_theory.py`
- Modify: `schemas/filter.py` (`LessonGenerateRequest`), `schemas/lemma.py` (`NewCardsResponse`), `schemas/lesson.py`, `models/enums.py` (`ExerciseType.THEORY_DISCOVERY = "theory_discovery"`, `THEORY_QUESTION = "theory_question"`), `api/v1/endpoints/lessons.py`, `services/lesson_service/completion.py`, `read.py`

**Interfaces:**
- Consumes: Task 8 `update_srs_for_theory_card`; Task 10 `card_response`, `course_generation`.
- Produces:
  - `LessonGenerateRequest.include_theory: bool = False`; `NewCardsResponse.theory_cards: list[TheoryCardResponse] = []`.
  - `TheoryExerciseData(theory_card_id: int, theory_question_id: Optional[int] = None, exercise_type: Literal["theory_discovery", "theory_question"], result: Literal["success", "hint", "fail"], start_time: datetime, end_time: datetime)`.
  - `CompleteLessonRequest.theory_exercises: list[TheoryExerciseData] = []`; `CompleteLessonResponse.updated_theory_cards_count: int = 0`.
  - `read.lesson_theory_cards(session, *, user_id, native, learning, mode: Literal["learned", "practice"], limit: int, now, rng) -> list[TheoryCardResponse]`: `learned` gives due cards in the deck; `practice` gives cards in the deck by `last_review_time` (oldest first).
  - `review.record_theory_exercises(session, *, user_id: int, lesson: Lesson, items: list[TheoryExerciseData]) -> int` (the number of cards updated). It raises `ValueError("Theory card not found")` for a card that is missing, has no content, or is in another learning language than the lesson's, and `ValueError("Theory question not found")` for a question of another card.

- [ ] **Step 1: Write the failing tests:**
  - `test_generate_without_flag_is_unchanged`: no `theory_cards` items.
  - `test_generate_learned_adds_due_theory_cards`: `max_n` 14 gives at most 2; cards not due and other languages are left out.
  - `test_complete_discovery_puts_card_in_bin_1`: a lesson of kind `new` with an empty `exercises` list and one `theory_discovery` exercise → 200, bin 1, `next_review_at` set, `updated_theory_cards_count == 1`.
  - `test_complete_question_answers`: a success moves the bin up; a fail drops it; exercise rows carry both ids.
  - `test_complete_retry_counts_once`: the same `client_lesson_id` twice moves the bin once.
  - `test_complete_rejects_foreign_card_and_question` (400).
  - `test_old_payload_still_completes`: an existing word-only payload gets the same response as before, plus `updated_theory_cards_count: 0`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
  - `generate_lesson`: for `learned` and `practice` with `include_theory`, set `theory_cards` from `lesson_theory_cards(limit=max(1, (request.max_n or 10) // 7), now=datetime.utcnow(), rng=random.Random())`.
  - `complete_lesson_logic`: after the lesson row exists and the word exercises are stored, call `record_theory_exercises`. The `client_lesson_id` early return already covers retries.
  - Allow `exercises` to be empty when `theory_exercises` isn't.
- [ ] **Step 4: Run the tests, plus** `tests/lessons -q`. Expected: PASS.
- [ ] **Step 5: Commit:** "Lessons: theory cards in review lessons and their answers on completion".

---

### Task 12: Docs, full suite, push

**Files:**
- Modify: `docs/data-model.md`, `docs/api-documentation.md`, `AGENTS.md` (one short "Course" section), `api/ERD.md` if it lists tables

- [ ] **Step 1: Document** the four tables and the two exercise columns, the `/course` routes and the lesson fields, and the three jobs. In AGENTS.md: "The Course is theory cards (`app/services/course_service/`); the `grammar_*` tables and routes serve app builds from before it and go when they're gone."
- [ ] **Step 2: Run** `make api-test`. Expected: PASS with coverage ≥ 46.
- [ ] **Step 3: Run** `make prepush`. Expected: OK (file sizes and lint).
- [ ] **Step 4: Commit** the docs and `git push origin development`.

---

### Task 13: Admin: Guides becomes Course (learnfromdata)

**Files** (repo `learnfromdata`, `private/admin/src/apps/talivo/`):
- Create: `course/CourseTab.tsx`, `course/courseRuns.ts`, `course/hooks/useCourseOverview.ts`, `course/hooks/useCourseOverview.test.ts`
- Modify: `../../apps.tsx` (config entry `{ id: 'course', label: 'Course', component: CourseTab, ownSidebar: true }` replaces `guides`), `lib/contracts/adminCardsContract.ts` (`RunJobType` gains `'course_catalog' | 'theory_cards' | 'theory_images'`)

**Interfaces:**
- Consumes: `GET /api/v1/admin/course/overview` (Task 6); the existing admin-run calls with job types `course_catalog`, `theory_cards` and `theory_images`.
- Produces:
  - a table per pair and level: total cards, how many are current, older or missing, and how many have an image, the catalog's text model, users;
  - "Generate catalogs" (`course_catalog`, max 1), "Generate cards" (`theory_cards`, max 20) and "Generate images" (`theory_images`, max 20) panels with the pair and level filters, as `GuidesGenerate.tsx` does.

  Analytics → Reading stays as it is (it reads the old Course).

- [ ] **Step 1: Write the failing hook test**: the overview response maps to table rows with the four counts and the stem.
- [ ] **Step 2: Run** the admin's test command (the one `useGuidesAnalytics.test.ts` uses). Expected: FAIL.
- [ ] **Step 3: Implement** the tab, reusing `GuidesFilters` and the generate panel component that `GuidesGenerate.tsx` uses, with the new job types.
- [ ] **Step 4: Run** the tests and the admin build. Expected: PASS. Then check the tab in the browser against staging.
- [ ] **Step 5: Commit and push** learnfromdata `main`.
