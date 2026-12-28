# Phrases Subject Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Split sentence cards out of the Words subject into a fourth subject, Phrases, with an explicit kind on every card and deck.

**Architecture:** `concept.kind` (new) and `topic.word_type` (existing) store where a card or deck lives: `words` or `sentences`. Kind is separate from format (`concept.word_type`, the part of speech, and `lemma.entry_kind`), which stays as it is. Backend first, compatible with old apps; then the app, where Words and Phrases are two instances of the same Cards, Learn and Create screens, each given a kind.

**Tech Stack:** FastAPI, SQLModel, Alembic, pytest (`api/`); Flutter, Provider (`app/`).

**Spec:** `docs/superpowers/specs/2026-12-28-phrases-subject-design.md`

## Global Constraints

- Kind values are exactly `words` and `sentences` (API field `kind`, existing param `card_kinds`, existing `topic.word_type`). Subject string for rankings, trophies and push: `phrases`. UI name: Phrases.
- Do not rename `topic.word_type`, `concept.word_type`, or any existing `StudyMode` name.
- A move never calls an LLM and never touches `user_lemma_script`, lemma or breakdown rows.
- A card made by a user never gets `concept.cefr`, a link to a level deck, a pack place or a shop entry.
- Level-word generation (cards whose part of speech an admin set) renders the same prompts as before; lemma prompt fingerprints (`llm_config/versions.py`) do not change.
- Old apps: a request without `kind` / `word_type` / `card_kinds` behaves as today (new deck: sentences; card list: both kinds).
- Migration SQL must run on SQLite and Postgres (tests use `create_all` on SQLite locally, Postgres in CI).
- New `/api/v1/topics/...` routes go in `EXPECTED_ROUTE_METHODS` (`scripts/check_route_contracts.py`).
- Flutter: naming and layering per `AGENTS.md`; 800 lines per file; these libraries have little room left, so new dialogs and helpers go in new non-`part` files: create_concept_section (12 lines), learn_controller (14), learn_screen (37), app_home (64), edit_concept_screen (none). Do not run `make hotspot-baseline`.
- New UI strings go in all 8 full ARB files (en, de, es, fr, it, lt, nl, pt) in `app/lib/src/l10n/`; regional files only when they differ. `test/l10n/arb_consistency_test.dart` is the check.
- Backend tests: `cd api && pytest tests/<file> -v`. App tests: `cd app && flutter test test/<file>`. Before every commit that touches the app: `make layering-check hotspot-check`.

## Review Focus

1. An old app saves a card with `topic_ids` of both kinds: expect 400 with a readable message and the card unchanged, not a 500 (Task 4).
2. A user names a private deck "A1 Vocab": its cards get no level and no pack link (Task 3).
3. The app is closed while cards generate: the "move to Phrases?" question still appears on next open (Tasks 7 and 14).
4. The classification call fails or returns junk: the card is still generated (sentence format, no question asked) and is not asked to classify forever (Task 7).
5. A deck with no cards, or whose every card belongs to someone else, is moved: the deck changes kind, the counts in the confirmation are right, nothing errors (Task 6).

---

### Task 1: Count cards that are in both kinds of deck (gate)

**Files:**
- Create: `api/scripts/report_kind_straddlers.py`
- Test: `api/tests/test_kind_straddlers.py`

**Interfaces:**
- Produces: `straddlers(bind) -> list[tuple[int, str, int]]` (sentences-deck id, deck name, number of its cards that are also in a words deck), importable by Task 2's migration test.

- [ ] **Step 1: Failing test** `test_straddlers_lists_sentence_decks_holding_cards_of_a_words_deck`: one concept linked to a `word_type="words"` topic and to a `word_type="sentences"` topic named "Mine", one concept only in "Mine". Assert `straddlers(session.connection()) == [(mine.id, "Mine", 1)]`. A second test with no shared card asserts `[]`.
- [ ] **Step 2:** Run, expect ImportError.
- [ ] **Step 3:** Implement `straddlers` with one portable `sa.text` query over `concept_topic` joined twice to `topic`; `main()` connects with the app's engine and prints one line per deck plus a total.
- [ ] **Step 4:** Run tests, expect PASS. Commit.
- [ ] **Step 5 (gate):** Run the script read-only against production and staging. If the total is 0, continue. If not, **stop and bring the counts to Désiré**: the spec leaves what to do with these cards to him.

### Task 2: `concept.kind` column, backfill, factories

**Files:**
- Create: `api/alembic/versions/248_concept_kind.py` (`down_revision = "247_cards_back_in_their_packs"`)
- Modify: `api/app/models/enums.py`, `api/app/models/concept.py`, `api/tests/factories.py`, `api/ERD.md`, `docs/data-model.md`
- Test: `api/tests/test_concept_kind_migration.py`

**Interfaces:**
- Produces:
  - `class CardKind(str, Enum)`: `WORDS = "words"`, `SENTENCES = "sentences"` (enums.py). `TopicWordType` stays; its values equal these.
  - Concept fields: `kind: CardKind` (string column, not null, server default `sentences`, indexed), `kind_suggestion: Optional[str]` (null, `words` or `sentences`), `needs_classification: bool` (not null, default false).
  - Migration function `backfill_kinds(bind) -> int` (rows set to `words`).
  - Factories: `make_topic(session, *, owner, name, word_type="sentences", visibility="private") -> Topic` (adds the owner `UserTopic`), `make_concept(session, *, user_id, term, kind="sentences", word_type=None, topic_ids=()) -> Concept`.

- [ ] **Step 1: Failing tests** (load the migration file with importlib as `tests/test_pack_twins_migration.py` does):
  - `test_card_in_words_deck_becomes_word`: concept without POS in a words deck → `kind == "words"`.
  - `test_card_in_sentences_deck_stays_sentence_even_with_pos`: concept with `word_type="noun"` only in a sentences deck → `sentences`.
  - `test_card_in_no_deck_follows_format`: no deck, `word_type="verb"` → `words`; no deck, no POS → `sentences`.
  - `test_migration_refuses_straddlers`: with a Task 1 straddler present, `backfill_kinds` raises `RuntimeError` whose message contains the deck name.
- [ ] **Step 2:** Run, expect failure (no column).
- [ ] **Step 3:** Add enum, model fields, factories. Write the migration in the style of `233_trophy_subject.py`: `op.add_column` ×3, `op.create_index("ix_concept_kind", "concept", ["kind"])`, then `backfill_kinds(op.get_bind())`, which first raises on straddlers (inline the Task 1 query; migrations do not import app code) and then runs two portable `UPDATE`s. Downgrade drops index and columns.
- [ ] **Step 4:** Run tests and `pytest tests -q -x` (the new default must not break existing tests). Add `kind` to the Concept entries of `api/ERD.md` and `docs/data-model.md`, with one line on kind versus format. Commit.

### Task 3: "Words deck" stops meaning "level deck"

**Files:**
- Modify: `api/app/services/concept_service/cefr_topics.py`, `api/app/services/concept_service/topic_links.py`
- Test: `api/tests/test_level_deck_guards.py`

**Interfaces:**
- Produces: `is_level_deck(topic: Topic) -> bool` (public, `word_type` words, and `parse_cefr_vocab_topic_name(topic.name)` is not None) and `level_deck_ids(session, topic_ids: Iterable[int]) -> set[int]`, both in `cefr_topics.py`.

- [ ] **Step 1: Failing tests**
  - `test_private_deck_named_like_a_level_gives_no_level`: user's private words deck "A1 Vocab" holding their card with `word_type="noun"`; after `align_concept_cefr_and_topics(session, concept, cefr_is_authoritative=False)`: `concept.cefr is None` and the link is still there.
  - `test_user_words_deck_accepts_card_without_pos`: `check_words_pack_holds_words` does not raise for a POS-less card in a private words deck "Mine".
  - `test_level_pack_still_refuses_a_sentence`: it raises `ValueError` for a POS-less card in public words deck "A1.1 Vocab".
  - `test_is_level_deck`: true for public words "A1.3 Vocab"; false for private words "A1.3 Vocab", public sentences "A1 Vocab", public words "Kitchen".
- [ ] **Step 2:** Run, expect the first two to fail.
- [ ] **Step 3:** `_cefr_topic_ids_by_band` (cefr_topics.py:97) only maps topics that are public and words; `check_words_pack_holds_words` (topic_links.py:37) only looks at level decks. Leave `pack_access`, `pack_order`, `shop/catalog`, `concept_merge`, `pack_order_load` alone: they already filter by pack name and public.
- [ ] **Step 4:** Run this file plus `tests/test_pack_order.py tests/test_vocab_packs_of_100.py tests/test_topics.py`. Commit.

### Task 4: Kind on create and update; decks hold one kind

**Files:**
- Modify: `api/app/schemas/concept.py`, `api/app/schemas/topic.py`, `api/app/services/concept_service/crud.py`, `api/app/services/concept_service/topic_links.py`, `api/app/services/topic_service/write.py`, `api/app/services/topic_service/read_queries.py`, `api/app/api/v1/endpoints/concepts.py`, `api/app/api/v1/endpoints/topics_read.py`, `api/app/services/dictionary_service.py`, `api/tests/test_topics.py` (lines 142-172 assert the opposite)
- Test: `api/tests/test_card_kind_rules.py`

**Interfaces:**
- Consumes: `CardKind`, factories (Task 2).
- Produces:
  - `CreateConceptOnlyRequest.kind: Optional[CardKind] = None`; `ConceptResponse.kind: CardKind`; `PairedDictionaryItem.kind: str`.
  - `CreateTopicRequest.word_type: Optional[TopicWordType] = None`.
  - `check_decks_match_kind(session, kind: CardKind, topic_ids: Iterable[int]) -> None` in `topic_links.py`; raises `ValueError('A words card cannot be in the sentences deck "<name>"')` (or the reverse). The text contains neither "cannot assign" nor "cannot update", so the endpoint answers 400.
  - `create_concept_with_topics(..., kind: Optional[CardKind] = None)`: when None, the kind of the given decks (they must agree), else `sentences`. Sets `needs_classification=True`.
  - `GET /topics`, `/topics/your-islands`, `/topics/shared-with-me`: `word_type` filters in every mode, not only `only_public`.

- [ ] **Step 1: Failing tests** (HTTP through `client`):
  - `test_create_card_takes_kind`: POST `/api/v1/concepts/generate-only` `{"term": "dog", "kind": "words"}` → response `concept.kind == "words"`; stored `needs_classification is True`.
  - `test_create_without_kind_follows_its_deck`: `topic_ids=[words_deck]`, no kind → `words`; no decks, no kind → `sentences`.
  - `test_create_into_deck_of_other_kind_is_400`: `kind="words"`, `topic_ids=[sentences_deck]` → 400, message names the deck, and no concept row is left.
  - `test_update_with_decks_of_both_kinds_is_400_and_changes_nothing` (Review Focus 1): PUT `/concepts/{id}` with one deck of each kind → 400; the card's links are as before.
  - `test_create_deck_takes_word_type`: POST `/topics` `{"name": "Verbs", "word_type": "words"}` → `word_type == "words"`; without the field → `sentences`.
  - `test_same_name_in_other_kind_is_a_new_deck`: an owned sentences deck "Trip", then create "Trip" with `word_type="words"` → a different id.
  - `test_own_decks_filter_by_word_type`: `GET /topics?only_own=true&word_type=words` returns only the words deck.
- [ ] **Step 2:** Run, expect failures.
- [ ] **Step 3:** Implement. In `create_concept_with_topics` and `update_concept_logic` call `check_decks_match_kind` right after `validate_user_can_assign_to_topics`, before any link is written. In `create_topic` (write.py:89-108) match an existing deck on name and kind, and take `word_type` from the request.
- [ ] **Step 4:** Update `tests/test_topics.py:142-172`, run both files, commit.

### Task 5: Card lists filter by the stored kind

**Files:**
- Modify: `api/app/services/filter_service/queries.py`, `api/app/api/v1/endpoints/concepts.py` (count/total), `api/tests/test_filter_card_kinds.py`
- Test: `api/tests/test_filter_card_kinds.py`

**Interfaces:**
- Produces: `apply_card_kinds_filter(query, card_kind_list, visible_language_codes=None)` filters on `Concept.kind`; `GET /concepts/count/total?kind=words|sentences` (optional).

- [ ] **Step 1: Failing tests**
  - `test_filter_reads_the_stored_kind_not_the_format`: a `kind="sentences"` concept with `word_type="noun"` and a word lemma is returned for `card_kinds=sentences` and not for `card_kinds=words`.
  - `test_no_card_kinds_returns_both` and `test_both_kinds_returns_both`.
  - `test_facet_counts_and_count_total_respect_kind`: `POST /dictionary/facet-counts` with `card_kinds=words` and `GET /concepts/count/total?kind=words` count only words.
- [ ] **Step 2:** Run, expect failures.
- [ ] **Step 3:** Replace the three-way inference (queries.py:300-328) with `Concept.kind`. Open `count_concepts_without_topic` and make it honour `card_kinds` if it does not. Rewrite the existing tests in this file that assert the old inference (for example :260) to set `kind` on their fixtures.
- [ ] **Step 4:** Run the file plus `tests/lessons`. Commit.

### Task 6: Moving a card or a deck

**Files:**
- Create: `api/app/services/kind_move_service.py`, `api/app/schemas/kind_move.py`
- Modify: `api/app/api/v1/endpoints/concepts.py`, `api/app/api/v1/endpoints/topics_write.py`, `scripts/check_route_contracts.py`
- Test: `api/tests/test_kind_moves.py`

**Interfaces:**
- Consumes: `is_level_deck`, `level_deck_ids` (Task 3), `user_is_first_owner` (`topic_service/shared.py`).
- Produces:
  - `MoveKindRequest {kind: CardKind, dry_run: bool = False}`.
  - `MoveKindResponse {kind: CardKind, moved_cards: int, dropped_cards: int, left_decks: list[LeftDeck]}` with `LeftDeck {topic_id: int, name: str, cards: int}`. `dropped_cards` = cards taken out of the moved deck instead of moved.
  - `POST /api/v1/concepts/{concept_id}/move-kind` and `POST /api/v1/topics/{topic_id}/move-kind`, both `MoveKindRequest -> MoveKindResponse`.
  - `move_card(session, user, concept_id: int, kind: CardKind, *, dry_run: bool) -> MoveKindResponse`, `move_deck(session, user, topic_id: int, kind: CardKind, *, dry_run: bool) -> MoveKindResponse`. Errors: `PermissionError` → 403, `LookupError` → 404, `ValueError` → 400.

Rules (from the spec): a card is moved by its creator or an admin; a deck by its first owner or an admin. A level deck, or a card in one, cannot be moved (400). Moving a card deletes all its deck links. Moving a deck sets its `word_type`; each of its cards that the mover created (any card, for an admin) and that is in no level deck gets the new kind and loses its links to every other deck of the old kind; every other card loses its link to the moved deck only. Every moved card gets `kind_suggestion = None`. Moving to the kind it already has is a no-op with zero counts. `dry_run` returns the same response and writes nothing.

- [ ] **Step 1: Failing tests**
  - `test_dry_run_counts_and_changes_nothing`: owner's sentences deck D with 3 own cards, one also in own sentences deck E, plus 1 card created by another user. `dry_run=true` to `words` → `moved_cards == 3`, `dropped_cards == 1`, `left_decks == [{"topic_id": E.id, "name": "E", "cards": 1}]`; deck and cards unchanged in the DB.
  - `test_deck_move_applies_the_same_plan`: same setup, `dry_run=false` → D is `words`, the 3 cards are `words` and only in D, the other user's card is `sentences` and in no deck of this owner.
  - `test_move_keeps_progress`: `make_card` progress row (bin, due date) is identical before and after.
  - `test_card_move_leaves_its_decks`: creator moves a card in 2 decks → `left_decks` has both, the card has no links, kind changed.
  - `test_only_creator_or_admin_moves_a_card`: a co-owner of the card's deck → 403; an admin → 200.
  - `test_only_first_owner_or_admin_moves_a_deck`: accepted co-owner → 403; admin on someone's private deck → 200.
  - `test_level_deck_and_its_cards_cannot_be_moved`: admin on "A1.1 Vocab" → 400; a card in it → 400.
  - `test_empty_deck_and_deck_of_only_foreign_cards` (Review Focus 5): empty deck → 200, all counts 0, kind changed; deck holding only another user's cards → `moved_cards == 0`, `dropped_cards == n`, deck empty afterwards.
  - `test_move_to_same_kind_is_a_no_op`.
- [ ] **Step 2:** Run, expect 404s (no routes).
- [ ] **Step 3:** Implement: build one plan object in both functions and apply it only when `dry_run` is false, so the confirmation and the move cannot disagree. Add the topics route to `EXPECTED_ROUTE_METHODS`.
- [ ] **Step 4:** Run the file and `python scripts/check_route_contracts.py`. Commit.

### Task 7: The AI's verdict at creation, and the question

**Files:**
- Create: `api/app/services/lemma_service/classification.py`, `api/app/llm_config/classify.yaml`
- Modify: `api/app/services/lemma_service/generation_context.py`, `api/app/llm_config/README.md`, `api/app/llm_config/versions.py` (register the new prompt under its own scope only), `api/app/schemas/concept.py`, `api/app/api/v1/endpoints/concepts.py`
- Test: `api/tests/test_card_classification.py`, extend `api/tests/test_llm_config.py`

**Interfaces:**
- Consumes: `move_card` (Task 6), `ALLOWED_POS_ENGLISH` (`lemma_service/service.py:45`), `call_llm_json`.
- Produces:
  - `classify_card_text(term: str, description: Optional[str]) -> Optional[str]`: one LLM call returning JSON `{"kind": "word" | "sentence", "pos": <one of ALLOWED_POS_ENGLISH> | null}`; returns the part of speech for a word, `None` for a sentence; raises `ValueError` on invalid output.
  - `ensure_card_classified(session, concept_id: int) -> None`: does nothing unless `concept.needs_classification`. Otherwise, under a Postgres advisory lock on the concept id (skipped on other databases), re-reads the flag, calls `classify_card_text`, writes `concept.word_type` (for a word), sets `kind_suggestion` to the verdict's kind when it differs from `concept.kind`, clears `needs_classification`, commits. On any classification error: logs, clears the flag, writes nothing else.
  - `GET /api/v1/concepts/kind-suggestions -> list[KindSuggestion]`, `KindSuggestion {concept_id: int, term: str, kind: CardKind, suggested_kind: CardKind}`: the caller's own cards with a suggestion.
  - `POST /api/v1/concepts/kind-suggestions/answer`, body `{concept_ids: list[int], accept: bool}` → `{moved: int}`. Accept moves each card with `move_card`; decline only clears `kind_suggestion`. Both routes are declared before `/concepts/{concept_id}`.

Why this shape: generation runs one job per language in parallel, each reading the concept. Classifying once, before the lemma prompt is built, gives every language the same verdict, and the lemma prompts stay exactly as they are (a classified word simply has a part of speech, like a level word), so no fingerprint changes.

- [ ] **Step 1: Failing tests** (patch `classify_card_text` / `call_llm_json`; no provider call):
  - `test_word_created_in_words_gets_a_pos_and_no_question`: kind words, classifier returns `"noun"` → `word_type == "noun"`, `kind_suggestion is None`, flag cleared, and `load_lemma_generation_context(...).entry_kind == "word"`.
  - `test_sentence_created_in_words_is_flagged`: classifier returns None → `word_type is None`, `kind_suggestion == "sentences"`, `kind == "words"`.
  - `test_word_created_in_phrases_is_flagged_and_built_as_a_word`: kind sentences, `"verb"` → `word_type == "verb"`, `kind_suggestion == "words"`.
  - `test_level_word_is_never_classified`: `needs_classification=False` → the classifier mock is not called.
  - `test_classified_once_for_many_languages`: `ensure_card_classified` twice → one classifier call.
  - `test_classifier_failure_does_not_block_or_repeat` (Review Focus 4): classifier raises → no exception, flag cleared, no suggestion, `entry_kind == "sentence"`.
  - `test_user_card_never_gets_a_level`: after classification `concept.cefr is None`.
  - `test_suggestions_survive_and_are_listed` (Review Focus 3): flagged card → `GET /concepts/kind-suggestions` returns it for its creator and `[]` for another user.
  - `test_accept_moves_decline_keeps`: accept → kind changed, suggestion cleared, lemma rows untouched; decline → kind unchanged, suggestion cleared, and it is no longer listed.
  - In `test_llm_config.py`: the classify prompt renders, lists every `ALLOWED_POS_ENGLISH` value, and the lemma prompt versions asserted at :86 are unchanged.
- [ ] **Step 2:** Run, expect failures.
- [ ] **Step 3:** Implement. Call `ensure_card_classified` at the top of `load_lemma_generation_context` when it is given a `concept_id`; then check that `run_batch_lemma_generation_sync` (generation.py:197) and `generation_batch.py` reach it, and call it there too if they build their context another way. `classify.yaml` holds the role and rules: a single lexical item, including fixed multi-word expressions and separable or reflexive verbs, is a word; anything with a predicate, or a question or greeting formula, is a sentence. Document the prompt in the llm_config README.
- [ ] **Step 4:** Run this file and the README's offline set: `pytest tests/test_llm_config.py tests/test_word_details.py tests/test_lemma.py tests/test_lemma_generation_batch.py`. Commit.

### Task 8: Rankings, trophies and stats for Phrases

**Files:**
- Modify: `api/app/schemas/leaderboard.py`, `api/app/services/user_service/leaderboard.py`, `api/app/services/user_service/trophies.py`, `api/app/services/user_lemma_stats_service/summary_subjects.py`, `api/app/schemas/user_lemma_script.py`, comments in `api/app/models/trophy.py` and `api/app/schemas/trophy.py`
- Test: `api/tests/test_phrases_subject.py`, adjust `api/tests/test_users.py`, `test_unique_word_metrics.py`, `test_user_lemma_stats_shape.py`

**Interfaces:**
- Produces: `Subject.PHRASES = "phrases"`; `SUBJECTS = ("symbols", "words", "phrases", "rules")`; `LanguageStat.phrases_learning_count: int = 0`, `phrases_graduated_count: int = 0`; `add_phrases(session, *, user_id, stats, visible_language_codes)` called beside `add_symbols_and_rules`.

- [ ] **Step 1: Failing tests**
  - `test_words_ranking_ignores_sentence_cards`: a user practised word card "dog" and sentence card "the dog runs" → learning count for `words` is 1.
  - `test_phrases_ranking_counts_cards`: the same user → `phrases` is 1; a sentence card with two scripts still counts 1.
  - `test_unknown_subject_is_an_error`: `get_learning_leaderboard_data(session, "bogus", ...)` raises `ValueError` (today it silently counts rules).
  - `test_phrases_trophy_is_awarded`: `award_trophies_for_period` creates a trophy with `subject == "phrases"`; a trophy already stored with `subject == "words"` is unchanged.
  - `test_summary_has_phrases_counts`: `phrases_learning_count` and `phrases_graduated_count` in the summary response.
- [ ] **Step 2:** Run, expect failures.
- [ ] **Step 3:** Join `Concept` and filter `kind == "words"` in `_learning_word_term_rows` and `_graduated_word_term_rows`. Add `_learning_phrase_rows` and `_graduated_phrase_rows` returning distinct `(user_id, language_code, lemma_id)`. Give the four dispatchers and the two `_card_rows` functions an explicit branch per subject and a `ValueError` for anything else. The existing word fields of `LanguageStat` keep following the request's `card_kinds`, so old apps see what they saw.
- [ ] **Step 4:** Run the listed files and `tests/test_streaks.py tests/test_notification_preferences.py`. Commit. **The backend can be deployed here**: run `make api-test`, then release it before the app work lands.

### Task 9: App: kind and the fourth study mode

**Files:**
- Modify: `app/lib/src/features/shared/domain/card_kind.dart`, `study_mode.dart`, `app/lib/src/features/shared/providers/study_mode_provider.dart`, `app/lib/src/common_widgets/study_mode_switch.dart`, `app/lib/src/study_mode_tab_slot.dart`, `app/lib/src/features/shared/data/user_service.dart`, the 8 ARB files
- Test: `app/test/features/shared/domain/card_kind_test.dart`, `study_mode_provider_test.dart`, `app/test/study_mode_tab_slot_test.dart`, new `app/test/common_widgets/study_mode_switch_test.dart`

**Interfaces:**
- Produces:
  - `enum CardKind { words, sentences }` with `String get apiValue` (`'words'` / `'sentences'`), `static CardKind fromApi(String?)` (unknown → sentences), `StudyMode get mode`.
  - `StudyMode` values in this order: `symbols, vocabulary, phrases, theory`; `phrases.subject == 'phrases'`; `CardKind? get cardKind` (words for vocabulary, sentences for phrases, null otherwise).
  - `StudyModeTabSlot({mode, symbols, vocabulary, phrases, theory, ready})`.
  - ARB keys: `studyModePhrases` = "Phrases"; `studyModeSwitchLabel` = "Symbols, words, phrases or rules".
- Remove `kAllCardKinds` and `cardKindsParam` only in Task 10, when their last callers go.

- [ ] **Step 1: Failing tests**: `StudyMode.fromSubject('phrases') == StudyMode.phrases`; `fromName('phrases')`; provider `has(StudyMode.phrases)` is true and `modes` is `[vocabulary, phrases]` for a language without symbols or course; tab slot builds the phrases child only when first shown; the switch with four modes at 320 logical pixels wide throws no overflow and shows "Phrases".
- [ ] **Step 2:** Run, expect compile errors.
- [ ] **Step 3:** Implement; add the phrases case to every exhaustive switch the compiler reports (`app_home_state.dart` ~513 and ~522 get a temporary case equal to vocabulary until Task 12; `trophy_detail_drawer.dart:108`; `notification_bell.dart:182`). `user_service.dart:149` omits `subject` only for vocabulary. Update `app_home_bar_title_test.dart` (:62, :69) and `study_mode_provider_test.dart` (:72, :159): the switch now always shows.
- [ ] **Step 4:** `flutter analyze --no-fatal-infos`, run the listed tests and `test/l10n/arb_consistency_test.dart`. Commit.

### Task 10: Cards screen per kind

**Files:**
- Modify: `app/lib/src/features/shared/domain/base_filter_state.dart`, `concept_filter_sheet_prefs.dart` and its store, `app/lib/src/common_widgets/filter_sheet/filter_sheet.dart` and `filter_sheet_learning.dart`, `app/lib/src/features/dictionary/**` (cards_screen, dictionary_screen and state, dictionary_controller, `dictionary_screen_data_helper.dart`, `dictionary_screen_body.dart:207`), `app/lib/src/features/shared/providers/pending_cards_refresh_bridge.dart`, the card processing store and `PendingCardSnapshot`, `words_first_open_store.dart`, `cards_list_settled.dart`, `app/lib/src/features/shared/data/topic_service.dart`, `dictionary_service.dart`, `app/test/support/cards_screen_harness.dart`
- Test: `app/test/features/dictionary/cards_screen_test.dart`, `concept_filter_sheet_prefs_store_test.dart`, replace `app/test/common_widgets/filter_sheet_word_type_test.dart`

**Interfaces:**
- Consumes: `CardKind` (Task 9); API `word_type` on own decks, `kind` on `GET /concepts/count/total`, `PairedDictionaryItem.kind` (Tasks 4, 5).
- Produces:
  - `CardsScreen({required CardKind kind, ...})`, `DictionaryScreen(kind:)`, `DictionaryController(kind:)`.
  - `BaseFilterState.fixedCardKind` (set once; `getEffectiveCardKinds()` returns exactly it; `resetFilterValues` keeps it; a saved value never overrides it).
  - `PairedDictionaryItem.kind` (`CardKind`), `PendingCardSnapshot.kind`.
  - `TopicService.getTopics({userId, onlyOwn, CardKind? kind})`, `getYourTopicIslandsPage({limit, offset, CardKind? kind})`, `DictionaryService.getConceptCountTotal({CardKind? kind})`.
  - `PendingCardsRefreshBridge` holds its callbacks per `CardKind`.
  - Device keys: Words keeps today's keys; sentences appends `_sentences` (filter prefs for both scopes, `_dictionaryCacheName`, `words_opened_`). `CardsListSettled` and `WordsFirstOpenStore._firstThisRun` become per kind.

- [ ] **Step 1: Failing tests**
  - Cards screen of kind sentences sends `card_kinds=sentences` in the list request and lists only sentences decks in its filter sheet; of kind words, `words`.
  - `filterActive` is false when the only filter is the fixed kind.
  - The filter sheet has no `filter_type_words` / `filter_type_sentences` keys.
  - Prefs saved under today's key with `card_kinds={'sentences'}` load into a words instance with kind `words`; a sentences instance reads and writes the `_sentences` key.
  - A pending card of kind words appears in the words list and not in the sentences list.
- [ ] **Step 2:** Run, expect failures.
- [ ] **Step 3:** Implement. Deck lists are filtered where they enter the screen: `DictionaryScreenDataHelper.loadTopics` (:96) and `syncTopicsForLanguageSwitch` (:84). `selectFollowedDeckInSavedFilters` writes only to the scopes of the deck's own kind. Delete `_buildCardKindFilter` and its call (filter_sheet.dart:397), then `kAllCardKinds` and `cardKindsParam`.
- [ ] **Step 4:** Run the feature's tests, analyze, `make layering-check hotspot-check`. Commit.

### Task 11: Learn per kind

**Files:**
- Modify: `app/lib/src/features/learn/**` (learn_tab_screen, learn_screen and state, learn_controller and its filter parts, `learn_screen_listeners.dart`, `learn_screen_filter_sheet.dart`, `learn_hub_tour_keys.dart`, `lesson_start_widget.dart:106`), `app/lib/src/app_home_tour_coordinator.dart`, `starter_topics.dart`, `app/lib/src/common_widgets/filter_sheet/filter_sheet_topic_order.dart`, the single-concept lesson notifier
- Test: `app/test/features/learn/learn_kind_test.dart`, `app/test/common_widgets/filter_sheet_topic_order_test.dart`

**Interfaces:**
- Consumes: Task 10's `fixedCardKind`, `TopicService` kind params, prefs keys.
- Produces: `LearnTabScreen({required CardKind kind, ...})`, `LearnScreen(kind:)`, `LearnController(kind:)`; `LearnHubTourKeys.startLearning(CardKind kind)` (one key per kind; the tour uses `CardKind.words`); `SingleConceptLessonNotifier` requests carry the card's `CardKind`; `starterTopicIds(..., CardKind kind)`: for sentences, every deck on.

- [ ] **Step 1: Failing tests**: a sentences Learn hub requests lessons, Leitner distribution and totals with `card_kinds=sentences`; its `_loadTopics` fallback selects only sentences decks; two hubs mounted together raise no duplicate-GlobalKey error; `starterTopicIds` for words still starts on A1.1.
- [ ] **Step 2:** Run, expect failures.
- [ ] **Step 3:** Implement. Every place that falls back to "all topic ids" (learn_screen_listeners.dart:253, :263, :284, :297; `_onTopicsChanged` :186; learn_screen_filter_sheet.dart:25, :31, :152, :168) reads the kind's decks; route them through one getter on the screen state rather than filtering at each site. `learn_controller` and `learn_screen` have 14 and 37 lines of room: new code goes in a new part or helper file.
- [ ] **Step 4:** Tests, analyze, layering and hotspot checks. Commit.

### Task 12: App home shows four subjects

**Files:**
- Modify: `app/lib/src/app_home_state.dart` (~293-347, ~513-527, :181-193, :353), `app/lib/src/app_home_push_route.dart`
- Test: `app/test/app_home_push_route_test.dart`, `app/test/common_widgets/study_mode_edge_swipe_test.dart`, new `app/test/app_home_phrases_test.dart`

**Interfaces:**
- Consumes: `CardsScreen(kind:)`, `LearnTabScreen(kind:)`, `StudyModeTabSlot(phrases:)`.

- [ ] **Step 1: Failing tests**: selecting Phrases shows a `CardsScreen` with `kind == CardKind.sentences` on the Cards tab and a `LearnTabScreen` of that kind on Learn; switching back keeps the Words instance's scroll position (it stays mounted); a single-card lesson request for a sentence card selects Phrases; `cards_due` still opens Learn on Words.
- [ ] **Step 2:** Run, expect failures.
- [ ] **Step 3:** Add `_phrasesCardsScreenKey` and `_phrasesLearnScreenKey`, the two builders and the real scrollToTop cases (replacing Task 9's temporary ones). `app_home` has about 64 lines of room.
- [ ] **Step 4:** Tests, analyze, checks. Commit.

### Task 13: Create per kind

**Files:**
- Modify: `app/lib/src/features/dictionary/presentation/screens/cards_screen.dart` (`_openCreate`), `app/lib/src/features/create/**` (create_screen, create_concept_section, create_concept_controller and `_create` part), `app/lib/src/features/create/data/concept_service.dart`, `app/lib/src/features/topics/presentation/widgets/create_topic_drawer.dart`, `community_decks_drawer.dart`, `community_decks_public_section.dart`, `topic_decks_browser_cache.dart`, `app/lib/src/features/shared/data/topic_service.dart`, `default_filter_sheet_topic_actions_delegate.dart`
- Test: `app/test/features/create/create_concept_controller_create_test.dart`, `app/test/features/topics/topic_decks_browser_cache_test.dart`, new `app/test/features/topics/create_topic_drawer_kind_test.dart`

**Interfaces:**
- Consumes: `kind` on `POST /concepts/generate-only`, `word_type` on `POST /topics` (Task 4).
- Produces: `GenerateFlashcardsScreen(kind:)`, `CreateConceptSection(kind:)`, `CreateConceptController(kind:)`; `ConceptService.createConceptOnly({..., required CardKind kind})` and the `CreateConceptCall` typedef gain `kind`; `TopicService.createTopic(name, {required userId, required CardKind kind, ...})`; `showCreateTopicDrawer(..., required CardKind kind)`; `CommunityDecksDrawer(kind:)` showing one kind; `TopicDecksBrowserCache` keyed by kind.

- [ ] **Step 1: Failing tests**: creating from a words Create sends `kind: 'words'`; its deck chips hold only words decks; a deck made from the chips row is sent with `word_type: 'words'`; the decks browser opened from Phrases requests `word_type=sentences` for public and own decks and shows no words bucket.
- [ ] **Step 2:** Run, expect failures.
- [ ] **Step 3:** Implement. `create_concept_section` has 12 lines of room: pass `kind` through and put anything else in new files. Create-tutorial and tour copy that says "word" is reworded to "card" in the ARB files so it fits both subjects.
- [ ] **Step 4:** Tests, analyze, checks. Commit.

### Task 14: The "move to the other subject?" question

**Files:**
- Create: `app/lib/src/features/shared/domain/kind_suggestion.dart`, `app/lib/src/features/shared/data/kind_suggestion_service.dart`, `app/lib/src/features/shared/providers/kind_suggestion_provider.dart`, `app/lib/src/common_widgets/kind_suggestion_sheet.dart`
- Modify: `app/lib/main.dart` (register the provider), `app/lib/src/app_home_state.dart` (listen and show; keep it to a few lines), `create_concept_controller_lemma.dart` (refresh at all-complete ~:105 and at timeout ~:52), ARB files
- Test: `app/test/features/shared/kind_suggestion_provider_test.dart`, `app/test/common_widgets/kind_suggestion_sheet_test.dart`

**Interfaces:**
- Consumes: `GET /concepts/kind-suggestions`, `POST /concepts/kind-suggestions/answer` (Task 7).
- Produces: `KindSuggestion {int conceptId; String term; CardKind kind; CardKind suggestedKind}`; `KindSuggestionService.list()` and `.answer(List<int> conceptIds, {required bool accept})`; `KindSuggestionProvider` (`List<KindSuggestion> pending`, `Future<void> refresh()`, `Future<void> answer(CardKind suggestedKind, {required bool accept})`); `showKindSuggestionSheet(context, List<KindSuggestion>)`.
- ARB (English; plural forms as ICU): `kindSuggestionToPhrasesTitle` = "{count, plural, =1{This looks like a sentence} other{{count} of these look like sentences}}", `kindSuggestionToWordsTitle` = "{count, plural, =1{This looks like a word} other{{count} of these look like words}}", `kindSuggestionMoveToPhrases` = "Move to Phrases", `kindSuggestionMoveToWords` = "Move to Words", `kindSuggestionKeep` = "Keep here".

- [ ] **Step 1: Failing tests**: the provider refreshes on sign-in and when the create poll finishes or times out; with 2 pending toward sentences the sheet shows "2 of these look like sentences", both terms, and the two buttons; "Move to Phrases" calls `answer(accept: true)` with both ids and empties `pending`; "Keep here" calls `accept: false`; pending suggestions toward different kinds show as two sheets, one after the other; with nothing pending no sheet opens (Review Focus 3: the provider's first refresh after app start is what shows a question left over from a closed app).
- [ ] **Step 2:** Run, expect failures.
- [ ] **Step 3:** Implement. After an accepted move, notify `UserCardsDataRefreshNotifier` so both lists reload.
- [ ] **Step 4:** Tests, analyze, checks. Commit.

### Task 15: Moving a deck or a card from its edit screen

**Files:**
- Create: `app/lib/src/features/shared/domain/kind_move_result.dart`, `app/lib/src/features/shared/data/kind_move_service.dart`, `app/lib/src/common_widgets/kind_move_confirm_dialog.dart`, `app/lib/src/common_widgets/kind_picker_row.dart`
- Modify: `app/lib/src/features/profile/presentation/widgets/topic_edit_sheet.dart`, `profile_topic_drawer_actions.dart` (`_saveSettingsSheet` :143), `app/lib/src/features/dictionary/presentation/screens/edit_concept_screen_ui.dart` and its controller (`_getUserTopics` :212, `_preservedTopicIds` :224), ARB files
- Test: `app/test/common_widgets/kind_move_confirm_dialog_test.dart`, `app/test/features/dictionary/edit_concept_controller_fields_test.dart`, new `app/test/features/profile/topic_edit_sheet_kind_test.dart`

**Interfaces:**
- Consumes: the two `move-kind` endpoints (Task 6).
- Produces: `KindMoveResult {CardKind kind; int movedCards; int droppedCards; List<LeftDeck> leftDecks}`; `KindMoveService.moveDeck(int topicId, CardKind kind, {required bool dryRun})` and `.moveCard(int conceptId, CardKind kind, {required bool dryRun})`; `Future<bool> showKindMoveConfirmDialog(context, KindMoveResult plan, {required bool isDeck})`; `KindPickerRow({required CardKind value, required ValueChanged<CardKind> onChanged, required bool enabled})`.
- ARB (English): `kindPickerLabel` = "Lives in", `kindMoveDeckTitle` = "Move this deck to {subject}?", `kindMoveCardTitle` = "Move this card to {subject}?", `kindMoveCardsMoved` = "{count, plural, =1{1 card moves} other{{count} cards move}}", `kindMoveCardsDropped` = "{count, plural, =1{1 card is not yours to move and leaves this deck} other{{count} cards are not yours to move and leave this deck}}", `kindMoveLeavesDeck` = "{count, plural, =1{1 card leaves {deck}} other{{count} cards leave {deck}}}", `kindMoveConfirm` = "Move".

- [ ] **Step 1: Failing tests**: the picker is enabled in the deck sheet only for the deck's first owner or an admin, and never for a vocab pack (`Topic.isVocabPack`); choosing the other kind and saving calls `moveDeck(dryRun: true)`, shows the dialog with the counts from the response (3 moved, 1 dropped, "1 card leaves E"), and calls `moveDeck(dryRun: false)` only after "Move"; cancelling changes nothing. In the card screen the picker is enabled only for the creator or an admin; the deck buttons list only decks of the card's kind; after a move `_preservedTopicIds()` is empty so the save does not send old decks back.
- [ ] **Step 2:** Run, expect failures.
- [ ] **Step 3:** Implement, following the private-to-public confirm at `profile_topic_drawer_actions.dart:152`. `edit_concept_screen` has no room: the picker and dialog live in the new files, and the screen gains only the call.
- [ ] **Step 4:** Tests, analyze, checks. Commit.

### Task 16: Rankings, trophies and profile in the app

**Files:**
- Modify: `app/lib/src/features/community/presentation/widgets/language_learners_tab.dart` (:37-46, :227-240), `community_leaderboards_tab.dart:12`, `app/lib/src/features/profile/domain/statistics.dart`, `learning_languages_card.dart` (:26, :358, :524), `trophies_card.dart`, `app/tool/trophies/generate.py` inputs; add `app/assets/images/trophies/emblem_phrases_learn.png` and `emblem_phrases_graduate.png`
- Test: `app/test/features/profile/trophies_card_test.dart`, `trophy_art_fit_test.dart`, `learning_languages_card_test.dart`

**Interfaces:**
- Consumes: `Subject.PHRASES`, `phrases_learning_count`, `phrases_graduated_count` (Task 8).
- Produces: `LanguageStat.phrasesLearningCount`, `phrasesGraduatedCount`.

- [ ] **Step 1: Failing tests**: the rankings subject list is Symbols (when present), Words, Phrases, Rules (when present); a trophy with subject `phrases` renders its emblem and opens Phrases from its drawer; the profile language row shows a Phrases column and fits at 320 logical pixels wide; the profile's word counts are requested with `card_kinds=words`.
- [ ] **Step 2:** Run, expect failures.
- [ ] **Step 3:** Implement. Make the two emblems with the existing generator, in the style of the words emblems; read the generator first, and if it needs a paid image service, stop and ask Désiré before spending. `language_learners_tab` has about 60 lines of room.
- [ ] **Step 4:** Tests, analyze, checks. Commit.

### Task 17: Docs and the full check

**Files:**
- Modify: `docs/flutter-features.md`, `docs/api-documentation.md`, `docs/architecture.md` (subjects), `AGENTS.md` (two lines: kind versus format, and that a words deck is not a level deck)

- [ ] **Step 1:** Update the docs.
- [ ] **Step 2:** Run `make api-test`, `make app-test`, `make prepush`. All pass.
- [ ] **Step 3:** Walk the spec's "What the learner sees" on the app against staging: switch, both Cards and Learn, create in each subject with a word and a sentence, the question, a deck move with a card in two decks, a card move, rankings. Note anything that differs.
- [ ] **Step 4:** Commit. Release order: backend with migration 248 first (Task 1's gate must have passed for production), then the app.
