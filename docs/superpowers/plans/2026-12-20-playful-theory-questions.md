# Playful theory questions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make lesson theory questions feel lively: kind label, raised pressable tiles, pop/shake/burst feedback with haptics, a first-try streak, and an explanation card.

**Architecture:** Three small presentation widgets in `course/presentation/widgets/question/` (motion, tile, header) used by the existing bodies and `TheoryQuestionView`. The streak is counted in `ExerciseCarouselWidget` from the theory results it sees and passed down `ExerciseWidget` → `TheoryQuestionExerciseWidget` → `TheoryFlipCard` → `TheoryQuestionView`.

**Tech Stack:** Flutter (Material 3), `flutter_test`. No new packages.

**Spec:** `docs/superpowers/specs/2026-12-20-playful-theory-questions-design.md`

## Global Constraints

- Vocabulary exercises do not change; scoring, reported outcomes, sounds and the flip stay as they are.
- No new packages. No repeating animations (tests use `pumpAndSettle`).
- `MediaQuery.disableAnimationsOf(context)` true → no pop, shake or burst (state colours and icons still show).
- The question card keeps the same height before and after answering (existing test).
- Existing keys (`choiceKey`, `promptKey`, `explainKey`, match/order keys, close keys) stay on tappable/visible widgets.
- New copy in every `app_*.arb` base locale (en, de, es, fr, it, lt, nl, pt). Files ≤ 800 lines.

## Review Focus

- Going back to an answered question and forward again must not count it twice in the streak → test in Task 3.
- A hint or a fail resets the streak; only `TheoryResult.success` adds one → test in Task 3.
- Theory cards outside lessons (course screen) show no streak badge → test in Task 2 (`streak: null`).
- Reduced motion: tapping still works and settles → test in Task 2.
- Order question: a wrong full sentence still returns the words to the bank and shakes, without blocking taps → covered by existing order logic; test in Task 2.

---

### Task 1: Motion, tile and header widgets

**Files:**
- Create: `app/lib/src/features/course/presentation/widgets/question/question_motion.dart`
- Create: `app/lib/src/features/course/presentation/widgets/question/question_tile.dart`
- Create: `app/lib/src/features/course/presentation/widgets/question/question_header.dart`
- Modify: `app/lib/src/l10n/app_*.arb` (keys `questionKindPick`, `questionKindFill`, `questionKindMatch`, `questionKindOrder`, `questionStreak` with `{count}`)
- Test: `app/test/features/course/question_widgets_test.dart`

**Interfaces — Produces:**
- `QuestionFeedback({Key? key, required Widget child, int popTick = 0, int shakeTick = 0, bool burst = false})` — pops (and bursts if `burst`) when `popTick` changes, shakes when `shakeTick` changes.
- `QuestionTile({Key? key, Key? tapKey, required Widget child, required Color fill, VoidCallback? onTap, String? badge, IconData? trailingIcon, Color? trailingColor, BorderSide border = BorderSide.none, bool compact = false})` — raised tile whose edge sinks while pressed; `tapKey` goes on the `InkWell`; `selectionClick` haptic on tap.
- `QuestionKindLabel({required QuestionPayload payload})`, key `QuestionKindLabel.labelKey = 'question-kind-label'`.
- `QuestionStreakBadge({required int streak})`, key `QuestionStreakBadge.badgeKey = 'question-streak'`; renders nothing below 2.

- [ ] Tests: kind label shows "Pick one" for an mcq payload; streak badge shows "3 in a row" for 3 and nothing for 1; a `QuestionTile` with `tapKey` calls `onTap`; `QuestionFeedback` with changed `shakeTick` settles under `pumpAndSettle`.
- [ ] Implement; run `flutter test test/features/course/question_widgets_test.dart` → PASS.
- [ ] Commit.

### Task 2: Use them in the question view

**Files:**
- Modify: `question/question_choice_bodies.dart` (mcq/match/order use `QuestionTile` + `QuestionFeedback`; mcq letter badges A–D; ✓/✕ trailing icons)
- Modify: `question/question_close_body.dart` (sentence wrapped in `QuestionFeedback`)
- Modify: `theory_question_view.dart` (header row with kind label + streak, `_popTick`/`_shakeTick`, haptics `mediumImpact` right / `heavyImpact` wrong, explanation card with lightbulb; new `int? streak`)
- Modify: `theory_flip_card.dart` (new `int? streak`, passed to the view)
- Test: `app/test/features/course/theory_flip_card_test.dart` (add)

- [ ] Tests: quiz card shows the kind label; no streak badge when `streak` is null; a wrong then right mcq under `disableAnimations: true` still records `fail` and shows the explanation.
- [ ] Implement; run `flutter test test/features/course/` → PASS.
- [ ] Commit.

### Task 3: Lesson streak

**Files:**
- Modify: `learn/presentation/widgets/common/exercise_carousel_widget.dart` (`Map<int, TheoryResult> _theoryResults` keyed by index; `int _theoryStreakBefore(int index)` walks back over theory questions while `success`; wraps `onExerciseComplete` to record)
- Modify: `learn/presentation/widgets/common/exercise_widget.dart` (`int theoryStreak = 0`, passed on)
- Modify: `course/presentation/widgets/lesson/theory_question_exercise_widget.dart` (`int streak = 0`; shows `streak + 1` after a success, `0` after hint/fail, `streak` before answering)
- Test: `app/test/features/learn/theory_lesson_exercises_widget_test.dart` (add)

- [ ] Tests: two questions right first try → second shows "2 in a row" after answering; a wrong try then shows no badge; going back and forward over an answered question does not raise the count.
- [ ] Implement; run `flutter analyze --no-fatal-infos && flutter test` → PASS.
- [ ] Commit.
