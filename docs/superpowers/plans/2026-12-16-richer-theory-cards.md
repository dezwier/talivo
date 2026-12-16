# Richer theory cards and a hero card design — Implementation Plan

> For agentic workers: use superpowers:subagent-driven-development. Steps use `- [ ]`.

**Goal:** Theory cards stop looking empty: richer content (a key form, a fuller rule, a table whenever forms contrast, 2–3 examples), generated several cards per model call, and a card design with a hero band that looks full with or without an image.

**User decisions (2026-12-16):**
- Design as mocked up: every card front has a hero band at the top — the image (cover) when the card has one, otherwise a soft tint in the card's topic colour — with a small topic label ("Sounds · A1") and the card's key form in big type ("č = ch", "esu · esi · yra"; on an image it sits on a surface-coloured label). Below: title, the fuller rule, the table. The back: the examples (2–3). Every card the same size (unchanged), full with or without an image. With no image, or when it fails to load, drawn avatar-style art fills the band.
- Content "richer everywhere": raise the limits for the card itself (the print layout has to fit them or move to A6 — not part of this plan).
- Generate in batches: several cards per model call, at most 25 per call. Run one batch (≤ 25 cards, en→lt A1 from step 1, overwrite) on staging, no images.

**Contract:** card content gains `"key"` (string, the T form(s) at a glance, ≤ 18 characters; may hold a short `=` or `·`, no backticks). Old cards have no key: the app then shows the title in the hero. The card payload already carries `name`, `topic` and `category` (category = the name's first segment: morphology, syntax, discourse, pragmatics, lexicon_semantics, phonology, orthography, introduction).

**New limits (`api/app/services/course_service/limits.py`):** TITLE_MAX 32, KEY_MAX 18, RULE_MAX 260 (2–3 sentences: what, when, and the contrast or exception), TABLE_COLUMNS (2, 3), TABLE_ROWS_MAX 4, TABLE_CELL_MAX 16, EXAMPLES (2, 3), EXAMPLE_TEXT_MAX 60, EXAMPLE_TRANSLATION_MAX 70, FRONT_CHARS_MAX 480 (title + key + rule + table cells), table and examples together allowed (table optional: whenever forms contrast — most cards should have one), VISUAL_MAX 200, QUESTIONS unchanged, PRINT_* unchanged.

## Global Constraints
- AGENTS.md (both repos' rules: thin routers, services; Flutter vocabulary/layering; ≤ 800 lines per Dart file; prepush budgets).
- Never call the LLM API from tests; never run generation against production. The staging run is the controller's, not the implementer's.
- Never stage `app/test/print_preview/`; commit by pathspec in one command.

## Review Focus
1. A batch where one card breaks the limits: the others are stored; the broken one is retried alone (as today's single-card retry), never the whole batch twice.
2. A batch call that fails outright (timeout, bad JSON): every card in it is noted failed like today; the job goes on.
3. Old stored cards (no key, 1 example, no table) still parse and render.
4. A long rule plus a 4-row table on a small phone: the front scrolls inside the card, nothing clipped.
5. Hero without an image in dark mode: the tint and the key stay readable.

---

### Task 1 (backend): richer cards, made in batches
Files: `api/app/services/course_service/limits.py`, `content.py` (validate key, new limits, table+examples together), `card_prompt.py` (prompt for the richer card with key; a batch prompt for N catalog entries of one pair and level, the shared part once, an output object keyed by step), `card_generate.py` (generate a batch: one call, validate each card, store the valid ones, retry each invalid one alone with its problems as today), `card_validate.py` if needed, `app/crons/jobs/theory_cards.py` (`--batch N`, default 10, max 25; groups the work by pair and level in step order; `--max` still caps cards), the admin's card runs if they call `generate_card` directly (keep working, batch or single), `printable.py` untouched unless a limit name moved, docs (`api/app/crons/README.md`, `docs/api-documentation.md` card content shape).
- [ ] Tests (no network: a fake LLM client): new limits and key validation; table+examples together; a batch of 3 → 3 stored with one call; one invalid in a batch → 2 stored + 1 single retry; batch call raising → all 3 noted failed, the job continues; `--batch 30` capped at 25; old content (no key) still parses for reading.
- [ ] Commit.

### Task 2 (app): the hero card design
Files: `app/lib/src/features/course/domain/theory_card.dart` (`key`, nullable; `category`), `features/course/presentation/widgets/theory_flip_card.dart` and the front/back faces (`theory_card_view.dart` or new `theory_card_hero.dart`), topic label strings + colours (per category: 7 ARBs translated; colours from the app's theme palette, readable in light and dark), the back's examples list (2–3) styled like the mockup.
- [ ] Tests: key parsed / null for old cards; hero shows the image when `image_url`, the tint + key otherwise, the title when no key; topic label per category (unknown → a neutral label); faces still all the same height; long rule + 4-row table scrolls.
- [ ] Throwaway golden PNGs (real fonts) at 390×844, light and dark: the č card (no image, key "č = ch", 3-row table), the būti card (no image), a card with an image, an old card without key — saved to `/private/tmp/claude-501/s/146136236991/scratchpad/hero-cards/`; delete the throwaway test.
- [ ] Commit.

### Task 3 (app): the path in category stops with practice stops
*(Sizes superseded by 3b below: stops of at most 12, lessons of 3–4, not 8 and 4.)*
User decision (2026-12-16): "like before, the nodes on the path should group categories (sounds etc) with practices in between every 2-3 ish … all A1 sound cards in sound node … teaching 4 per lesson"; agreed: category stops of up to 8 cards, interleaved by catalog order, a practice stop after every 2–3 stops.
- Per CEFR level: group the board's steps by `category`; split a category into stops of at most 8 cards (balanced: 10 → 5+5, 44 → 6×~7–8) in step order; order the stops by their first card's step; name them by the topic label ("Sounds", "Forms 2" when a category is split); after every 2–3 learn stops (3 by default, 2 when the last two hold ≥ 14 cards) a practice stop over the cards of the learn stops since the last practice stop.
- A learn stop: done when all its cards with content are in the deck; current = the first stop not done; New takes the next 4 cards (was 3) of the current stop, in step order (cards "coming soon" skipped).
- A practice stop: opens when its learn stops are done; tapping it starts a practice lesson (questions only, kind practice, one question for each of its made cards, in random order); done when each of its made cards is practiced (server `practiced_at`, set when a practice lesson answers one of its questions; never reset).
- The board shows stops instead of one node per card: icon per category, label, card count, progress (cards in deck / cards); practice stops look different (the shuffle icon, the practice colour). Tapping a learn stop opens a sheet listing its cards (tap a card = the read-only preview as now) with a "Learn" button when it's current. The "Next card" chip becomes "Next: <stop>" and starts New.
- Grouping is pure domain code (`features/course/domain/course_path.dart`), unit-tested; the API gains `practiced` on the board's steps (migration 209 adds `user_theory_card.practiced_at`).
- [ ] Tests: grouping (A1-like fixture: 4 intro, 10 sounds, 8 usage, 44 forms, 19 sentences, 4 words, 2 conversation → stop sizes ≤ 8, interleaving order, practice stops after 2–3); learn stop done/current; New = 4 of the current stop; practice stop open/done; empty level; a level with only coming-soon cards.
- [ ] Commit.

## Later decisions (2026-12-16)
- 3b: lessons of 3-4 cards, stops of at most 12, a small category joins a neighbour, a practice stop after 16 cards or 3 stops, at most 30 cards in a practice.
- 4: avatar-style backdrops behind the path.
- 5: example speakers on every TTS language; migration 210.
- 6: Reset course in Settings, which also drops the generation pin.
- 7: the strict order: a blue current practice stop, gold when done, everything after the current stop locked, New waits with "Practice first".
- Crons: `course_catalog` and `theory_cards` are off until the Course is settled.
