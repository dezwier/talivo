# Theory cards in the app — Implementation Plan

> For agentic workers: use superpowers:subagent-driven-development. Steps use `- [ ]`.

**Goal:** The app's Course tab runs on theory cards: the game-of-goose board from `GET /api/v1/course`, a card view (front: image, title, rule, table or examples; back: one question), new cards added to the deck, a review of due cards, theory cards inside review lessons, and every answer recorded through lesson completion. The old Course code (grammar catalog, guide articles, their quizzes) goes from the app.

**Architecture:** A new feature `app/lib/src/features/course/` (`data/` `domain/` `presentation/`, per AGENTS.md layering). Answers go through the existing lesson outbox (`features/learn/data/lesson_outbox_store.dart`, `lesson_service.dart`) as `theory_exercises` of a `POST /lessons/complete`, so they survive being offline like word answers. The goose board widgets stay and are retyped from `GrammarCatalogFeature` to a course step. The old quiz bodies (mcq, close, match, order) are reused for questions: same payload shapes.

**Spec:** `docs/superpowers/specs/2026-12-16-theory-cards-design.md` (the card, the questions, Leitner, lessons). Backend plan: `docs/superpowers/plans/2026-12-16-theory-cards-backend.md`.

## Global Constraints

- AGENTS.md vocabulary and layering: `*_service.dart` (network, `data/`), `*_controller.dart` (feature state), `domain/` pure; presentation never builds an `ApiClient`. No `*_manager`, `*_handlers`, `*_helpers`. Files ≤ 800 lines (aim far lower).
- API (backend `development`):
  - `GET /api/v1/course?native_language=&learning_language=` → `{native_language, learning_language, generation|null, steps: [{id, name, topic, category, cefr, step, title, image_url|null, has_card, in_deck, leitner_bin, graduated, due}]}`.
  - `GET /api/v1/course/cards/{id}` → `TheoryCardResponse {id, name, topic, category, cefr, step, image_url|null, content: {title, rule, table: {header:[..], rows:[[..]]}|null, examples: [{text, translation}], audio: bool, words: [..], visual}, question: {id, type, kind, prompt, explain, payload}|null, face_first: "rule"|"question", leitner_bin, graduated}`; 404 when not available.
  - `POST /api/v1/course/review {native_language, learning_language, card_ids?, topic?, cefr?, due_only?, max_n?}` → `[TheoryCardResponse]`.
  - `POST /lessons/generate` gains `include_theory: bool` → response gains `theory_cards: [TheoryCardResponse]` (learned/practice only).
  - `POST /lessons/complete` gains `theory_exercises: [{theory_card_id, theory_question_id|null, exercise_type: "theory_discovery"|"theory_question", result: "success"|"hint"|"fail", start_time, end_time}]`; `exercises` may be empty when `theory_exercises` isn't; response gains `updated_theory_cards_count`. Invalid theory items are dropped by the server (200).
  - Question payloads as the old quiz: mcq `{choices:[{id,text}], correct_id}`, close `{sentence, correct}`, match `{pairs:[...]}`, order `{tokens:[...]}` — read the old `grammar_article_quiz.dart` parsing for exact shapes.
- Lesson kinds: discovering a new card = kind `new`; answering in-deck cards (opened card, review) = kind `learned`; practice lessons keep `practice` (the server doesn't move Leitner for them).
- Strings in every locale the app has (`app/lib/l10n/app_*.arb`), regenerated; no hard-coded user text.
- Loading: use the app's existing loading placeholders (`learn_pulsing_placeholder`, `course_loading_placeholder`) at the size of the finished block; no spinners.
- `audio` on a card: ignored for now (no theory audio yet).
- Tests: `cd app && flutter analyze --no-fatal-infos && flutter test`. Never stage `app/test/print_preview/` (the user's work in progress).

## Review Focus

1. A learner offline answers a card: the answer is queued and sent later, not lost; a retry never double-counts (same `client_lesson_id`).
2. A step whose card isn't generated yet (`has_card: false`) or a 404 card: shown as "coming soon", never a crash or endless placeholder.
3. Switching learning language reloads the board for the new pair; no stale board.
4. An unknown question type or malformed payload: the card still shows its rule; the question is skipped.
5. Old word lessons behave exactly as before when there are no theory cards.

---

### Task 1: Course data and domain

**Files:** create `features/course/domain/theory_card.dart` (TheoryCard, TheoryContent, TheoryTable, TheoryExample, TheoryQuestion, CourseStep, CourseBoard; `fromJson`), `features/course/domain/theory_answer.dart` (TheoryAnswer → the `theory_exercises` item JSON), `features/course/data/course_service.dart` (`board`, `card`, `review`), tests under `app/test/features/course/`. Move the quiz payload parsing (mcq/close/match/order) out of `features/learn/domain/grammar_article_quiz.dart` into `features/course/domain/theory_question_payload.dart` (neutral names), keeping the old file compiling until Task 5.

- [ ] Tests: JSON round trips for every type above (null table, empty examples, null question, unknown question type → `question == null` with the card intact); `course_service` against a fake `ApiClient` (paths, query, body).
- [ ] Implement; `flutter analyze` and the tests pass; commit.

### Task 2: Outbox and lessons carry theory answers

**Files:** `features/learn/domain/pending_lesson.dart` (+ `theoryExercises`, JSON with a default `[]` so stored lessons from before still load), `lesson_outbox_store.dart`, `lesson_service.dart` (send `theory_exercises` and `native_language` (the lesson's native language, as `/lessons/generate` got it); allow empty `exercises` when theory answers exist; `_trySend` unchanged for 4xx/5xx), `learn_service.dart` (`include_theory: true` for learned/practice; parse `theory_cards`), the learn session flow: theory cards appear after the word exercises of a learned/practice lesson as question exercises (use the Task 3 question view; until A3 lands, a placeholder widget is not acceptable — do A3 before wiring the UI part, or land A2's data part only and wire the UI in A4).

- [ ] Tests: an old stored PendingLesson JSON loads; a theory-only pending lesson sends `exercises: []` and its `theory_exercises`; a word-only lesson's request body is byte-identical to before.
- [ ] Implement; tests pass; commit.

### Task 3: Card view and answering

**Files:** `features/course/presentation/widgets/theory_card_view.dart` (front: image, title, rule, table or examples; flip to the back), `theory_question_view.dart` (mcq/close/match/order: move and rename the old quiz bodies from `grammar_article/grammar_article_quiz_bodies.dart` / `_quiz_page_close.dart` into `features/course/presentation/widgets/question/`), `features/course/presentation/course_card_controller.dart` (open a card, record an answer through the outbox, reveal `explain` and the rule after answering).

- [ ] Behaviour: `face_first == "rule"` (not in deck): front, then a primary button ("Add to my cards") records `theory_discovery` success (kind `new`) and shows the question as optional practice (not recorded). `face_first == "question"`: question first; the answer records `theory_question` with success/fail (a hint if the view offers one) (kind `learned`), then shows `explain` and the front.
- [ ] Widget tests for both flows, a card without image, a card with a table, a card with examples, a null question.
- [ ] Implement; tests pass; commit.

### Task 4: Course tab on theory cards

**Files:** `features/course/presentation/course_controller.dart` (board for the current pair; reload on language switch; refresh after answers), the new `features/course/presentation/screens/course_screen.dart` replacing the old one in the app shell (`app_home*.dart`), the goose board widgets retyped from `GrammarCatalogFeature` to `CourseStep` (move them to `features/course/presentation/widgets/board/`; keep their look), a "Review" action (due count from the board; opens a review session: `POST /course/review {due_only: true, max_n: 10}`, card by card with Task 3's question view, one lesson completion of kind `learned` at the end), step states: no card yet (locked, "coming soon"), new, in deck (bin dots), due (badge), graduated.

- [ ] Widget tests: board states; tapping a step opens the card; review with 0 due shows a quiet "nothing due" state; language switch reloads.
- [ ] Wire lessons' theory cards (Task 2) into the learn session with the question view.
- [ ] Implement; tests pass; commit.

### Task 5: Remove the old Course from the app

Delete the old data layer and UI (see `.superpowers/sdd/2026-12-16-theory-cards-backend/old-course-map.md` section 5): `grammar_catalog_service.dart`, `grammar_catalog_models.dart`, `grammar_article_quiz.dart`, `grammar_article_chapters.dart`, course practice filter (+store), latest course model (+store), old `course_screen.dart` (+tutorial), `guide_screen.dart`, `widgets/grammar_article/`, `widgets/grammar_catalog/` (move `learn_pulsing_placeholder` to a shared place first), the old `widgets/course/` pieces not reused, `settings_app_course_model_section.dart` (and its wiring), the dictionary grammar-tag badges (the server now always sends `grammar_tags: []`), their tests and fixtures, unused l10n keys in every locale (regenerate). Update `docs/flutter-features.md` and AGENTS.md's stale mention.

- [ ] `flutter analyze --no-fatal-infos` clean of new issues, `flutter test` passes, no file references the removed code; commit.
