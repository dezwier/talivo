# Pack order per language Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A learning language can have its own order of the cards inside a CEFR level, so its packs (A1.1, A1.2, ...) hold different cards than the shared packs; Japanese A1 is the first.

**Architecture:** `lemma.pack_place` holds a card's place in its level for that language. `pack_language_order` lists, per language, the pack topics that follow such an order. One function, `pack_links(language)`, returns "concept_topic as this language sees it" as a SQL selectable; every learner-facing reader of pack membership or order uses it instead of the table. The Japanese order and 32 word corrections are CSV files applied by a migration.

**Tech Stack:** FastAPI, SQLModel/SQLAlchemy, Alembic, pytest (SQLite locally, Postgres in CI).

**Spec:** `docs/superpowers/specs/2026-12-25-pack-order-per-language-design.md`

## Global Constraints

- Words move only within their CEFR level. A pack holds 100 places.
- A language without rows in `pack_language_order` behaves exactly as today.
- A card of an ordered level without a place for the language joins the last pack of the level, at position 101.
- A card the learner already started keeps passing the topic filter through its shared pack.
- Admin screens, crons and `filter_service/visibility.py` keep reading the shared table.
- Lemma corrections change the lemma's own rows only: no `lemma_version` row, model or prompt is touched.
- No Flutter change. Japanese is language code `jp`.
- Run tests from `api/` with `python -m pytest`.

## Review Focus

- A lemma created after the order was loaded (no place): the card must still be reachable, in the last pack.
- Two lemmas of one language on one card: the lowest place counts; the card appears once.
- A learner of another language (Dutch) following the same packs: nothing changes.
- A correction whose lemma no longer shows the expected old word (edited since, or staging data): skipped and logged, never overwritten.
- A free learner: place 100 is free, place 101 is locked, also when the card sat in A1.1 of the shared order.

---

### Task 1: Storage and the view

**Files:**
- Modify: `api/app/models/lemma.py` (add `pack_place: Optional[int] = None`, index `ix_lemma_language_pack_place` on `language_code, pack_place`)
- Create: `api/app/models/pack_language_order.py`, register in `api/app/models/models.py`
- Create: `api/app/services/concept_service/pack_view.py`
- Test: `api/tests/test_pack_view.py`

**Interfaces:**
- Produces: `PackLanguageOrder(language_code: str pk, topic_id: int pk, band: str, first_place: int, is_last: bool)`, table `pack_language_order`.
- Produces: `pack_links(language: Optional[str])` returning a selectable with `.c.concept_id`, `.c.topic_id`, `.c.position`. `None` returns `ConceptTopic.__table__`. Otherwise a `UNION ALL` of: shared rows of topics not listed for the language; placed cards (`topic_id` of the row whose `first_place <= place < first_place + 100` in the band of the card's shared pack, `position = place - first_place + 1`, lowest place per card); unplaced cards of a listed band (the `is_last` topic, position 101).
- Produces: `PACK_SIZE = 100`, `UNPLACED_POSITION = 101`.

- [ ] Tests: `test_none_is_the_shared_table`, `test_language_without_order_matches_shared`, `test_placed_card_moves_pack_and_position` (place 101 → second pack, position 1), `test_card_without_place_joins_last_pack`, `test_two_lemmas_lowest_place_once`, `test_other_decks_unchanged`.
- [ ] Run, see them fail; implement; run, see them pass; commit.

### Task 2: Readers follow the view

**Files:**
- Modify: `api/app/schemas/filter.py` (`learning_language: Optional[str] = None`), `api/app/services/filter_service/parsing.py` if it whitelists fields
- Modify: `api/app/services/filter_service/queries.py` (`apply_topic_filter(..., learning_language=None, user_id=None)`, `build_filtered_query`, `count_concepts_per_topic(..., learning_language=None)`)
- Modify: `api/app/services/filter_service/identity.py` (`resolve_filter_identity` fills `learning_language` from the viewer when unset)
- Modify: `api/app/services/concept_service/pack_order.py` (`pack_keys`, `pack_positions`, `pack_sort_key_subquery` take `language: Optional[str] = None`)
- Modify: `api/app/services/pack_access.py` (`locked_concept_ids_query`, `drop_locked`, `free_pack_progress` use the user's learning language)
- Modify: `api/app/services/pack_preview.py`, `api/app/services/course_service/vocabulary.py`, `api/app/services/dictionary_service.py`, `api/app/services/flashcard_service/card_meta.py` + `html_export.py`, `api/app/services/flashcard_export_service/exports.py`, `api/app/services/lesson_service/generation.py`, `api/app/services/notification_service/due_cards_count.py`, `api/app/services/user_lemma_stats_service/summary_*.py`
- Test: `api/tests/test_pack_language_order.py`

**Interfaces:**
- Consumes: `pack_links(language)`.
- Started rule in `apply_topic_filter`: with a language and a user, a card also passes when it is in a selected topic in the shared table and the user has a `UserLemmaScript` of a lemma of that language with `leitner_bin > 0` or a `last_review_time`.

- [ ] Tests: `test_dictionary_pack_holds_the_language_cards`, `test_other_language_learner_unchanged`, `test_pack_sort_and_positions_follow_language`, `test_free_learner_place_100_open_101_locked`, `test_started_card_stays_after_moving_pack`, `test_export_positions_follow_language`.
- [ ] Run, fail; implement; run whole suite; commit.

### Task 3: Loader, data and migration

**Files:**
- Create: `api/app/services/concept_service/pack_order_load.py`
- Create: `api/app/data/pack_orders/jp_A1.csv` (concept_id, place, japanese, reading, english, scores, block, note, corrected_from)
- Create: `api/app/data/lemma_corrections/jp_A1.csv` (concept_id, old_text, text, reading, ipa, description, example_sentence)
- Create: `api/alembic/versions/235_pack_language_order.py`
- Test: `api/tests/test_pack_order_load.py`

**Interfaces:**
- `apply_corrections(bind, language: str, rows: list[dict]) -> tuple[int, list[str]]`: for each row, the lemma of the card in that language whose default-script text equals `old_text`; sets the default script text, `latin_translit` text, `lemma.ipa`, `lemma.description`, `lemma_word.example_sentence`, `lemma.updated_at`; deletes its `grammar_breakdown` rows. Returns how many changed and a line per skipped row. Running twice changes nothing more.
- `apply_order(bind, language: str, band: str, rows: list[dict]) -> tuple[int, list[str]]`: clears the language's places of cards in the band's packs, sets `pack_place` on every lemma of the language on each listed card, and rewrites the language's `pack_language_order` rows from the public `{band}.{n} Vocab` topics (`first_place = (n-1)*100+1`, highest n `is_last`). Cards without a lemma are reported.
- `read_csv(name: str) -> list[dict]` reads from `app/data/`.

- [ ] Tests: order sets places and view shows it; missing lemma reported; correction applied, version rows untouched, breakdowns gone; mismatched old word skipped; second run is a no-op; shipped CSVs are well formed (1,000 distinct ids, places 1..1000, 32 corrections each referring to a listed card whose `japanese` equals the corrected text).
- [ ] Migration 235: add column, index, table; call both loaders for `jp`, `A1`; print counts and skips. Downgrade drops them (corrections stay).
- [ ] Run whole suite; commit; push to `development`.

### Task 4: Roll-out

- [ ] Staging deploy is green; read A1.1 for `jp` through the dictionary API and compare with the CSV's first 100.
- [ ] Promote to production (`make promote` equivalent: fast-forward `main` to `development`) once checks pass; verify on production the same way.
- [ ] Write the skill `.claude/skills/language-pack-order/SKILL.md`: read cards, score twice, correct words, build the order (script kept in `api/scripts/pack_order/`), commit CSVs, new migration calling the loaders.
