# Vocab Pack Order Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Pack cards have a stored position and topic group; lessons, the dictionary and exports follow it; one dry-run script fixes the A1.1 senses, deletes grammar-only cards and fills every pack back to 200.

**Architecture:** `concept_topic` carries `position` and `group_name`. One helper module turns pack links into a sortable key (level, pack number, position), in Python for lessons and as a portable SQL expression for the dictionary (tests run on SQLite, production on Postgres: no regex in SQL). Exports already keep the order the app asks for, so the app's dictionary sort decides them.

**Tech Stack:** FastAPI, SQLModel, Alembic, pytest; Flutter for the sort option.

**Spec:** `docs/superpowers/specs/2026-12-13-vocab-pack-order-design.md`

## Global Constraints

- Every pack holds exactly 200 cards; the data script refuses to apply otherwise.
- Routers stay thin; logic in `api/app/services/`. Files stay under ~800 lines.
- No new suffixes on the Flutter side (AGENTS.md vocabulary).
- Production data changes only through the script, dry run unless `--apply`, staging first.
- Work lands on `development`.

## Review Focus

- A card in two packs (should not happen, but user decks plus a pack is normal): it sorts by its lowest pack key.
- A lesson over a user deck (no positions): today's random draw must be unchanged.
- A lesson over a pack plus a user deck: ordered pack cards first, the rest random after them.
- A card whose level changes: it gets the next position in its new pack and loses the old one.
- A pack sort in the dictionary with cards outside any pack: they come last, by id, and paging stays stable.

---

### Task 1: Position and group on pack links

**Files:**
- Modify: `api/app/models/concept_topic.py`
- Create: `api/alembic/versions/196_concept_topic_position.py` (revises `195_lesson_client_id`)
- Modify: `api/app/services/concept_service/cefr_topics.py` (`_replace_cefr_links`)
- Test: `api/tests/test_vocab_packs.py`

**Interfaces:**
- Produces: `ConceptTopic.position: Optional[int]`, `ConceptTopic.group_name: Optional[str]`; a new pack link made by `align_concept_cefr_and_topics` gets `position = max(position in that topic) + 1` (1 when empty).

- [ ] Test `test_a_new_card_joins_the_end_of_its_pack`: pack `B1.1 Vocab` with links at positions 1 and 2; a new B1 concept aligned with `cefr_is_authoritative=True` gets position 3 and `group_name is None`.
- [ ] Test `test_a_card_that_changes_level_gets_the_next_position_there`: card at A2.1 position 5 moved to B1 lands at B1.1 with the next position; no A2 link left.
- [ ] Run both, expect failure on the missing column.
- [ ] Add the two columns, the migration (two `add_column`, nullable; downgrade drops them), and the next-position logic.
- [ ] Run `pytest tests/test_vocab_packs.py tests/test_model_registry.py -q` (or the repo's schema test), expect pass. Commit.

### Task 2: Pack order helper and ordered lessons

**Files:**
- Create: `api/app/services/concept_service/pack_order.py`
- Modify: `api/app/services/lesson_service/generation.py` (`_prioritize_units_by_script_order_slice` and its two callers' signatures)
- Test: `api/tests/test_pack_order.py`, `api/tests/lessons/test_generation.py`

**Interfaces:**
- Produces:
  - `pack_rank(topic_name: str | None) -> int | None`: `band_index * 100 + pack_number` (`A1.3 Vocab` -> 3, `B1.10 Vocab` -> 210), None for non-pack names.
  - `pack_keys(session, concept_ids: Iterable[int]) -> dict[int, int]`: per concept the lowest `pack_rank * 1000 + position` over its pack links that have a position; concepts without one are absent.
  - `pack_sort_key_subquery(session)`: a subquery `(concept_id, pack_key)` built from a `case` over the pack topic ids (portable), for the dictionary.
- `_prioritize_units_by_script_order_slice(units, max_n, script_learning_order_by_id, pack_key_by_concept: dict[int, int] | None = None)`: within a script bucket, units whose concept has a key come first in ascending key order; the others are shuffled after them as today.

- [ ] Tests in `test_pack_order.py`: `pack_rank` values above; `pack_keys` picks the lowest key for a card in two packs and skips a card with only a user deck.
- [ ] Test in `test_generation.py`, `test_new_cards_come_in_pack_order`: three concepts in `A1.1 Vocab` at positions 3, 1, 2, `max_n=2`, `card_mode: "new"`: the lesson holds positions 1 and 2. The existing shuffle test must still pass unchanged.
- [ ] Test `test_pack_cards_come_before_unordered_cards`: one pack card and two user-deck cards, `max_n=1`: the pack card.
- [ ] Run, expect failures; implement; run `pytest tests/test_pack_order.py tests/lessons -q`, expect pass. Commit.

### Task 3: Dictionary sort `pack`, and the app uses it

**Files:**
- Modify: `api/app/services/dictionary_service.py` (`VALID_SORT_BY`, `apply_sorting`, new `apply_pack_sorting`)
- Test: `api/tests/test_dictionary.py`
- Modify: `app/lib/src/features/dictionary/presentation/controllers/dictionary_state_controller.dart` (`SortOption.packOrder` -> `'pack'`), the `SortOption` enum's file and the sort menu that lists the options (label "Course order"), l10n strings.
- Test: the existing dictionary controller/sort tests under `app/test/features/dictionary/`.

**Interfaces:**
- Consumes: `pack_sort_key_subquery(session)` from Task 2.
- `sort_by="pack"`: outer join the subquery, `order_by(pack_key.asc().nulls_last(), Concept.id.asc())`. The validation message lists `pack`.
- App: `SortOption.packOrder` is the default sort of a fresh dictionary state; a stored user choice wins. Exports need no change (they keep the asked order).

- [ ] API test `test_pack_sort_follows_pack_then_position`: cards at A1.2 pos 1, A1.1 pos 2, A1.1 pos 1 and one card outside any pack come back in the order A1.1/1, A1.1/2, A1.2/1, outside.
- [ ] Run, fail, implement, `pytest tests/test_dictionary.py -q`, pass. Commit.
- [ ] App: add the option, the label, the default; `flutter analyze && flutter test test/features/dictionary`. Commit.

### Task 4: The data script

**Files:**
- Create: `api/scripts/vocab_order/apply_vocab_order.py`, `api/scripts/vocab_order/order.tsv` (pack, group, concept id, in order: the December 2026 review list from git `c74d2a4f^:api/scripts/vocab_packs/packs.tsv`, A1.1 rows re-ordered by hand), `moves.tsv` (concept id, to pack, group), `deletes.tsv` (concept id, reason), `new_cards.tsv` (term, word type, meaning, example, pack, group, after-term).
- Test: `api/tests/test_apply_vocab_order.py`

**Interfaces:**
- `plan_changes(session, order_rows, moves, deletes, new_cards) -> Plan` with `Plan.pack_sizes: dict[str, int]`, `Plan.lines: list[str]`, `Plan.errors: list[str]`; pure reads.
- `apply(session, plan)`: deletes, moves, creates, then writes `position` 1..n and `group_name` per pack. Refuses when `plan.errors` is non-empty. An error for: a pack not at 200, an id in a list that is not in the live data, a live pack card missing from `order.tsv` (it is appended to its pack's end and reported, not an error), a moved or deleted card whose live term differs from the list's term.
- Deleting a concept reuses the existing admin delete path (lemmas, images, links, user progress) rather than raw deletes.
- CLI: `python scripts/vocab_order/apply_vocab_order.py [--apply]`; prints the lines, the sizes and the errors; exit 1 on errors.

- [ ] Tests on a small fixture (packs of 3 via a `pack_size` parameter): a swap keeps both packs full and positions are 1..3 in list order; a delete without a fill-in is refused; a term mismatch is refused; a live card missing from the order list lands last.
- [ ] Run, fail, implement, pass. Commit.
- [ ] Fill the four TSVs from the spec's tables. Commit.

### Task 5: Verify

- [ ] `cd api && pytest tests/ -q` and the repo lint (`make lint-all`), `make hotspot-check`, `make layering-check`.
- [ ] Dry run against staging; read the output: every pack 200, the A1 moves as in the spec. Report it; applying waits for a go.
