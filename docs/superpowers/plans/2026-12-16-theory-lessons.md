# Theory lessons like vocab lessons — Implementation Plan

> For agentic workers: use superpowers:subagent-driven-development. Steps use `- [ ]`.

**Goal:** Theory cards are learned in lessons that work exactly like vocab lessons: the same lesson screen (carousel, header, Next button, results screen, outbox), a discovery exercise per new card shown in the vocab card's shell, then question exercises, Leitner as for words. Started from a start card on the Course tab. Learn-tab lessons become words only again.

**User decisions (2026-12-16):**
- Start: the Course tab gets the same lesson start as the Learn tab — New / Review / Practice. Tapping a board square only previews that card (no recording).
- New lesson: the next 3 cards on the board that have content and aren't in the deck (board order): 3 discoveries, then a question per card.
- Review: due cards (`POST /course/review {due_only: true, max_n: 10}`), questions only. Practice: cards in the deck, questions only, kind `practice` (server doesn't move Leitner).
- Separate: Learn-tab lessons don't include theory any more (`include_theory` false/absent; the inline theory phase and its view go).
- Card faces (vocab card shell: `CardSlab`, radius 16, `dictionaryCardBoxShadow()`, the vocab card's width/height, flips on tap or horizontal drag like `DictionaryItemWidget`):
  - Front: the atomic bit about the learning language, explained in the native language — image band (only if `image_url`), title, rule, table.
  - Back: the examples (text + translation).
  - In a question exercise the back is the question instead of the examples, and the card starts on that face; flipping to the front before answering is allowed and makes the result `hint` (a correct answer after a flip = hint; wrong = fail).
- Images optional: the card must look complete without one.

**Architecture:** `Exercise` gains a theory variant: `ExerciseType.theoryDiscovery` / `theoryQuestion` (apiValues `theory_discovery` / `theory_question`) and a nullable `TheoryCard? theoryCard`; theory exercises are built client-side. Every place that assumes `exercise.concept` (keys, audio prefetch, backfills, tracking, report card, `exercisesPayload`) skips or handles theory. Tracking a theory exercise produces a `TheoryAnswer` (`addTheoryAnswer`), so it lands in `PendingLesson.theoryExercises` through the existing draft/outbox/complete path; `exercises` stays `[]` for theory-only lessons (server accepts). The Course tab runs the lesson with the same lesson widgets and lesson lifecycle as the Learn tab — no second carousel or results screen.

**Backend:** no change needed (`/course`, `/course/review {card_ids|due_only|max_n}`, `/lessons/complete` with `theory_exercises` and kinds new/learned/practice exist). Check before assuming.

## Global Constraints
- AGENTS.md vocabulary/layering/file size (prepush hotspot budgets: `learn_controller` library ≤ 1291 lines, `learn_screen` ≤ 1876 — don't grow them; put new code in new files).
- Strings in all 7 ARBs (`app/lib/src/l10n/`), translated; regenerate.
- Loading placeholders, no spinners.
- Never stage `app/test/print_preview/`; commit by pathspec.

## Review Focus
1. Word lessons are unchanged (request bodies, flow, results) now that theory is out of them.
2. A theory lesson killed midway keeps its answers in the draft like a word lesson; no double counting on retry.
3. A card with a malformed/unknown question: the question exercise is skipped, the discovery still works.
4. A board with fewer than 3 new cards, none, or all "coming soon": New is disabled with an honest label, never an empty lesson.
5. Flip-before-answer counts as hint exactly once; flipping after answering changes nothing.

---

### Task 1: Theory exercises in the lesson carousel
Files: `features/learn/domain/exercise.dart`, `exercise_type.dart`, `exercise_widget.dart`, `exercise_carousel_widget.dart`, `learn_lesson_controller` tracking, audio prefetch/backfills, `lesson_service.dart` `exercisesPayload`, the report card; new `features/course/presentation/widgets/lesson/theory_discovery_exercise_widget.dart`, `theory_question_exercise_widget.dart`, and the flippable theory card in the vocab card's shell (`features/course/presentation/widgets/theory_flip_card.dart`), reusing `TheoryCardFront` content and the existing question bodies.
- [ ] Tests: building theory exercises from cards (discovery+question for new; question only for review/practice; unplayable question skipped); tracking → the right `TheoryAnswer` (discovery success; question success/fail; flip-then-correct = hint); exercisesPayload ignores theory; a word-only lesson's exercises/payload/report unchanged; widget tests for both faces with/without image, the question face first in quizzes.
- [ ] Commit.

### Task 2: Course tab lessons; theory out of Learn lessons
Files: Course screen + a start card (New / Review / Practice, counts from the board; disabled states), starting the shared lesson flow with theory exercises and the right kind (new/learned/practice), the results screen, board refresh + `LessonCompletionNotifier` after a lesson; square tap = read-only preview in the same flip card; remove `showTheoryCard`'s "Add to my cards" flow, `CourseReviewController`'s own pager, `LessonTheoryHelper`, `LessonTheoryCardsView`, `isTheoryPhase`, `include_theory` in `LearnService`, and their strings/tests.
- [ ] Tests: start card states; a New lesson of 3 → kind new with 3 discoveries + answers in one completion; Review → learned; Practice → practice; Learn lessons send no `include_theory` and show no theory.
- [ ] Commit.
