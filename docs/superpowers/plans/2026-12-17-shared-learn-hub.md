# Shared Learn Hub Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Course tab's hub gets the Learn tab's one-screen shape (today's lessons, a path strip, the Leitner bins); the goose board moves to its own page.

**Architecture:** The Learn hub's arrangement (`lesson_start_widget_actions.dart`) is extracted into one `LearnHubLayout` widget that both tabs fill. Course computes its bins on the phone from the board it already loads (plus three Leitner settings the API adds to `GET /course`), shows a five-stop window of the path in a strip, and opens the existing `CourseLevelPathCard` on a full-screen `CourseBoardPage`.

**Tech Stack:** Flutter (Provider, `ChangeNotifier`), FastAPI + SQLModel, pytest, flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-17-shared-learn-hub-design.md`

## Global Constraints

- The Learn (vocab) hub must render and behave as now: fits one screen, tour keys, filter chip on the bins card, bin drawer, refresh, loading placeholder. Its existing tests stay green unchanged.
- No vocab path; no change to `LearnHubSessionCards` or to lessons.
- Production `.dart` files under ~800 lines (`make prepush` checks). Talivo naming: no `*_manager`, `*_handlers`, `*_helpers`; `domain/` imports no Flutter UI.
- New user-facing strings go in all 7 ARB files (`app/lib/src/l10n/app_{en,de,es,it,lt,nl,pt}.arb`), then `cd app && flutter gen-l10n`.
- Work on `development`; commit each task by path (`git commit -- <paths>`), never `git add -A` (the tree has unrelated untracked files).

## Review Focus

1. **Course finished** (`CoursePath.current == null`): the strip shows the last level's last stops, all done, no highlighted stop. → Task 3 test `whole course done`.
2. **Current stop near a level's edge** (first stop, last stop, level of fewer than 5 stops): the window shifts to keep up to 5 stops and never runs off the level. → Task 3 tests.
3. **Coming-soon cards** (`hasCard == false`): never counted in a bin, never listed in a bin sheet. → Task 2 test.
4. **API without the new fields** (an older staging/production API): the theory chart uses `LeitnerDistribution`'s defaults (graduation bin 8). → Task 2 test.
5. **Tapping an empty bin**: no sheet opens. → Task 7 test.

---

### Task 1: `GET /course` sends the Leitner settings

**Files:**
- Modify: `api/app/schemas/course.py` (`CourseBoardResponse`)
- Modify: `api/app/services/course_service/read.py` (`board`)
- Test: `api/tests/course/test_course_api.py`

**Interfaces:**
- Produces: `GET /api/v1/course` body gains `graduation_bin: int`, `review_intervals_hours: list[int]`, `review_interval_bin_8_plus_hours: int` (same names and meaning as the vocab statistics' Leitner distribution).

- [ ] **Step 1: Write the failing test** `test_board_sends_the_leitner_settings` in `test_course_api.py`, using the file's `_setup` and `PARAMS`:

```python
from app.services.platform_config.service import (
    get_leitner_graduation_bin, get_leitner_review_bin_8_plus_hours, get_leitner_review_intervals_hours,
)

def test_board_sends_the_leitner_settings(client):
    with Session(engine) as session:
        headers = bearer(_setup(session))
    body = client.get("/api/v1/course", params=PARAMS, headers=headers).json()
    assert body["graduation_bin"] == get_leitner_graduation_bin()
    assert body["review_intervals_hours"] == get_leitner_review_intervals_hours()
    assert body["review_interval_bin_8_plus_hours"] == get_leitner_review_bin_8_plus_hours()
```

- [ ] **Step 2: Run it, expect FAIL** (`KeyError: 'graduation_bin'`): `cd api && .venv/bin/python -m pytest tests/course/test_course_api.py -q -k leitner_settings`
- [ ] **Step 3: Implement.** Add the three fields to `CourseBoardResponse` (required, no defaults) and fill them in `board()` from the three `platform_config.service` getters, also for a board without a generation.
- [ ] **Step 4: Run it, expect PASS**, then the course suite: `cd api && .venv/bin/python -m pytest tests/course -q`
- [ ] **Step 5: Commit** `api/app/schemas/course.py api/app/services/course_service/read.py api/tests/course/test_course_api.py` — "Course board: send the Leitner graduation bin and review intervals".

### Task 2: Theory Leitner distribution from the board

**Files:**
- Modify: `app/lib/src/features/course/domain/theory_card.dart` (`CourseBoard`)
- Create: `app/lib/src/features/course/domain/course_bins.dart`
- Test: `app/test/features/course/course_bins_test.dart`
- Modify: `app/test/features/course/course_fakes.dart` (`courseBoard` gains optional `graduationBin`, `reviewIntervalsHours`, `reviewIntervalBin8PlusHours`)

**Interfaces:**
- Produces: `CourseBoard.graduationBin` (`int?`), `.reviewIntervalsHours` (`List<int>?`), `.reviewIntervalBin8PlusHours` (`int?`), parsed from the Task 1 keys, null when absent.
- Produces: `LeitnerDistribution courseLeitnerDistribution(CourseBoard board)` in `course_bins.dart` (imports `features/profile/domain/statistics.dart`).
- Produces: `List<CourseStep> courseBinCards(CourseBoard board, int bin)` — the made cards (`hasCard`) whose `leitnerBin == bin`, in step order.

- [ ] **Step 1: Write the failing tests** in `course_bins_test.dart`:

```dart
test('counts made cards per bin with the board's settings', () {
  final d = courseLeitnerDistribution(courseBoard([
    courseStep(1),                                  // bin 0
    courseStep(2, inDeck: true, bin: 2, due: true),
    courseStep(3, inDeck: true, bin: 2),
    courseStep(4, hasCard: false),                  // coming soon: not counted
  ], graduationBin: 5, reviewIntervalsHours: [1, 2, 3, 4, 5, 6, 7], reviewIntervalBin8PlusHours: 99));
  expect([for (final b in d.distribution) b.count], [1, 0, 2, 0, 0, 0]);
  expect(d.distribution[2].countDue, 1);
  expect(d.distribution[2].countNotDue, 1);
  expect(d.newConceptsCount, 1);
  expect(d.graduationBin, 5);
  expect(d.reviewIntervalsHours, [1, 2, 3, 4, 5, 6, 7]);
  expect(d.reviewIntervalBin8PlusHours, 99);
  expect(d.languageCode, 'it');
});

test('a board from an API without the settings uses the defaults', () {
  final d = courseLeitnerDistribution(courseBoard([courseStep(1)]));
  expect(d.graduationBin, 8);
  expect(d.reviewIntervalsHours, [3, 12, 24, 48, 96, 168, 336]);
  expect(d.reviewIntervalBin8PlusHours, 672);
});

test('a bin lists its made cards in step order', () {
  final board = courseBoard([courseStep(3, inDeck: true, bin: 1), courseStep(1, inDeck: true, bin: 1),
      courseStep(2, hasCard: false, bin: 1), courseStep(4)]);
  expect([for (final s in courseBinCards(board, 1)) s.id], [1, 3]);
});

test('CourseBoard reads the settings from JSON', () {
  final board = CourseBoard.fromJson({'native_language': 'en', 'learning_language': 'it', 'steps': [],
      'graduation_bin': 6, 'review_intervals_hours': [2, 4], 'review_interval_bin_8_plus_hours': 50});
  expect((board.graduationBin, board.reviewIntervalsHours, board.reviewIntervalBin8PlusHours), (6, [2, 4], 50));
});
```

- [ ] **Step 2: Run, expect FAIL** (undefined `courseLeitnerDistribution`): `cd app && flutter test test/features/course/course_bins_test.dart`
- [ ] **Step 3: Implement.** Add the three nullable fields to `CourseBoard`. `courseLeitnerDistribution` counts `board.steps.where((s) => s.hasCard)` by `leitnerBin` (`countDue` = `due` ones), `newConceptsCount` = bin-0 count, `firstNextReviewAt` null, and returns `.withAllBins()`; a null setting takes the value a default `LeitnerDistribution(languageCode: '', distribution: const [])` has, so the defaults live in one place.
- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit** the four files — "Course: the theory cards' Leitner bins from the board".

### Task 3: The path strip's window and locked cards

**Files:**
- Create: `app/lib/src/features/course/domain/course_strip.dart`
- Modify: `app/lib/src/features/course/domain/course_path.dart` (`CoursePath`)
- Test: `app/test/features/course/course_strip_test.dart`

**Interfaces:**
- Produces in `course_strip.dart`:

```dart
class CourseStripWindow {
  const CourseStripWindow({required this.cefr, required this.stops, required this.hereIndex,
      required this.position, required this.total});
  final String cefr;              // the level shown
  final List<CourseStop> stops;   // up to 5, path order
  final int hereIndex;            // index of the current stop in [stops]; -1 when the course is done
  final int position;             // 1-based place of the current stop (or of the last stop) in its level
  final int total;                // stops in the level
}

/// Null when there are no levels.
CourseStripWindow? courseStripWindow(CoursePath path, List<CourseLevel> levels);
```

- Produces on `CoursePath`: `bool isCardLocked(int cardId)` — true when the learn stop holding the card is locked (`isLocked`); false for an unknown id.

- [ ] **Step 1: Write the failing tests** (build levels with `courseBoardLevels(courseBoard([...]))` and `CoursePath.of(levels)`; a category of ≥ 3 cards makes one learn stop; three categories make learn, learn, learn, practice):
  - `current stop in the middle: two on each side` — a level of ≥ 7 stops with the current at index 3 → `stops` keys `A1-1`..`A1-5`, `hereIndex == 2`, `position == 4`, `total` = the level's stop count.
  - `current stop first: the window shifts right` — current at index 0 → `hereIndex == 0`, five stops from `A1-0`.
  - `current stop last: the window shifts left` — current is the level's last stop → `hereIndex == stops.length - 1`, last key = the level's last stop.
  - `a level of three stops shows all three` — `stops.length == 3`.
  - `the window is on the current stop's level` — A1 done, current in A2 → `cefr == 'A2'`.
  - `whole course done` — every card `inDeck` and `practiced` → `hereIndex == -1`, `cefr` = last level, `stops` = its last up-to-5 stops, `position == total`.
  - `a card in a locked stop is locked` — `isCardLocked(id of a card two stops after current)` true; a card of the current stop false; a card of a done stop false; `isCardLocked(999)` false.
- [ ] **Step 2: Run, expect FAIL:** `cd app && flutter test test/features/course/course_strip_test.dart`
- [ ] **Step 3: Implement.** Window: `start = (here - 2).clamp(0, max(0, n - 5))`, take up to 5. When `current == null`, use the last level whose stops are not empty. `isCardLocked` looks the card up in a `cardId → learn stop` map built in `CoursePath.of` (learn stops only: practice stops repeat their cards).
- [ ] **Step 4: Run, expect PASS**, plus `flutter test test/features/course/course_path_test.dart`.
- [ ] **Step 5: Commit** — "Course: the path strip's five-stop window, and which cards the path keeps locked".

### Task 4: One hub layout, used by the Learn tab

**Files:**
- Create: `app/lib/src/features/learn/presentation/widgets/learn_hub_layout.dart`
- Modify: `app/lib/src/features/learn/presentation/widgets/lesson_start_widget.dart`, `lesson_start_widget_actions.dart` (use the layout; move `_leitnerChartMinHeight`, `_leitnerChartMaxHeight`, `_hubRow`, the bins title and the bins card decoration with its `AvatarStyleBackdrop(seed: kLearnHubBinsArtSeed)` into it)
- Modify: `app/lib/src/features/learn/presentation/widgets/learn_hub_scroll_view.dart` (optional `scrollKey`)
- Test: `app/test/features/learn/learn_hub_layout_test.dart`

**Interfaces:**
- Produces:

```dart
class LearnHubLayout extends StatelessWidget {
  const LearnHubLayout({super.key, this.header, required this.sessionCards, this.strip,
      required this.chart, this.chartKey, this.chartAction, this.footer = const []});
  final Widget? header;          // full width, no padding added
  final Widget sessionCards;     // padded 16 sides, 16 top
  final Widget? strip;           // padded 16 sides, 16 top; omitted when null
  final Widget chart;            // inside the bins card, filling it (SizedBox.expand)
  final Key? chartKey;           // on the chart's RepaintBoundary (Learn's tour key)
  final Widget? chartAction;     // top-right corner of the bins card (Learn's filter chip)
  final List<Widget> footer;     // after the bins card (banners, bottom gap)
  static const chartMinHeight = 220.0;
  static const chartMaxHeight = 520.0;
}
```

- Produces: `LearnHubScrollView({required controller, required child, String scrollKey = 'learn-hub-list'})`.

- [ ] **Step 1: Write the failing tests** in `learn_hub_layout_test.dart`: (a) on a 390×844 screen inside `LearnHubScrollView`, the bins card fills the height the rest leaves (bottom of the card + footer height ≈ viewport bottom, as `learn_hub_fits_screen_test.dart` measures); (b) with `strip` given, the strip sits between session cards and the bins title, and the chart is shorter by the strip's height plus 16; (c) `chartAction` is found inside the bins card.
- [ ] **Step 2: Run, expect FAIL:** `cd app && flutter test test/features/learn/learn_hub_layout_test.dart`
- [ ] **Step 3: Implement** `LearnHubLayout` on `LearnHubFillColumn` (the flex index is the bins card's: 2 + header + strip), and make `_buildLearnHubBody` a call to it with the same children, keys and padding as today.
- [ ] **Step 4: Run, expect PASS**, then the unchanged Learn tests: `cd app && flutter test test/features/learn/`
- [ ] **Step 5: Commit** — "Learn hub: its layout as LearnHubLayout, for the Course tab too".

### Task 5: Path strip and bin sheet widgets

**Files:**
- Create: `app/lib/src/features/course/presentation/widgets/board/course_path_strip.dart`
- Create: `app/lib/src/features/course/presentation/widgets/board/course_bin_sheet.dart`
- Modify: the 7 ARB files (+ `flutter gen-l10n`)
- Test: `app/test/features/course/board/course_path_strip_test.dart`, `app/test/features/course/board/course_bin_sheet_test.dart`

**Interfaces:**
- Consumes: `CourseStripWindow` (Task 3), `courseBinCards` (Task 2), `CoursePath.isCardLocked` (Task 3).
- Produces:

```dart
class CoursePathStrip extends StatelessWidget {
  const CoursePathStrip({super.key, required this.window, required this.isLocked, this.onTap});
  final CourseStripWindow window;
  final bool Function(CourseStop stop) isLocked;
  final VoidCallback? onTap;              // opens the board page
  static const stripKey = 'course-path-strip';
}

Future<void> showCourseBinSheet(BuildContext context, {required LeitnerBinData bin,
    required LeitnerDistribution distribution, required List<CourseStep> cards,
    required bool Function(CourseStep card) isLocked, required ValueChanged<CourseStep> onOpenCard});
class CourseBinSheet extends StatelessWidget { static const sheetKey = 'course-bin-sheet';
    static String cardKey(int id) => 'course-bin-card-$id'; }
```

- New ARB keys (`en` / `de` / `es` / `it` / `lt` / `nl` / `pt`):
  - `courseStripStop` with placeholders `cefr` (String), `position` (int), `total` (int): "{cefr} · stop {position} of {total}" / "{cefr} · Station {position} von {total}" / "{cefr} · parada {position} de {total}" / "{cefr} · tappa {position} di {total}" / "{cefr} · stotelė {position} iš {total}" / "{cefr} · halte {position} van {total}" / "{cefr} · parada {position} de {total}".
  - `courseBinCardLocked`: "Unlocks on the path" / "Wird auf dem Pfad freigeschaltet" / "Se desbloquea en el camino" / "Si sblocca nel percorso" / "Atrakinama kelyje" / "Komt vrij op het pad" / "Desbloqueia no caminho".

- [ ] **Step 1: Write the failing tests.** Strip: shows `'A1 · stop 4 of 9'` for a window at position 4 of 9; the current stop is drawn with `CourseGooseStep`'s current look (find its here marker by the same key the board uses); a locked stop shows the lock as on the board; tapping anywhere on `stripKey` calls `onTap`; a done course (`hereIndex == -1`) highlights none. Sheet: title is `learnBinWithNewCards` for bin 0 and `aboutBinLabel('2')` for bin 2, subtitle `learnReviewInTime(...)` for bin > 0 from `distribution.reviewIntervalHoursForBin` (as `_openLeitnerBinDrawer` does); each card's title is listed under `cardKey(id)`; a locked card shows `Icons.lock_rounded` and `courseBinCardLocked`, and tapping it does not call `onOpenCard`; tapping an open card calls `onOpenCard` with it.
- [ ] **Step 2: Run, expect FAIL.**
- [ ] **Step 3: Implement.** The strip is one row of `CourseGooseStep`-style stops (reuse `course_goose_step_chrome.dart` pieces, smaller) joined by a line, with the label above, inside the hub card chrome (`course_hub_card_chrome.dart`). The sheet follows `CourseStopSheet`'s frame (handle, background, max 85 % height) and its card rows; the bin's dot colour is the one the Learn bin drawer uses.
- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit** — "Course: the path strip and the bin sheet".

### Task 6: The board on its own page

**Files:**
- Create: `app/lib/src/features/course/presentation/screens/course_board_page.dart`
- Modify: `app/lib/src/features/course/presentation/controllers/course_controller.dart` (`showCurrentLevel`)
- Modify: `app/lib/src/features/course/presentation/widgets/board/course_level_path_card.dart`, `course_goose_board.dart` (optional `hereKey`)
- Test: `app/test/features/course/course_board_page_test.dart`, `app/test/features/course/course_controller_test.dart`

**Interfaces:**
- Produces: `void CourseController.showCurrentLevel()` — sets `selectedCefr` to `path.current?.cefr ?? courseCurrentLevel(levels)` and notifies.
- Produces: `CourseLevelPathCard({..., GlobalKey? hereKey})` and `CourseGooseBoard({..., GlobalKey? hereKey})` — the key goes on the current stop's widget.
- Produces:

```dart
/// Pushes the board page over the tab. [onOpenStop] and [onContinue] are the tab's; a call that
/// starts a lesson goes through [closeThen], which pops the page first.
Future<void> showCourseBoardPage(BuildContext context, {required CourseController controller,
    required void Function(CourseStop stop, void Function(VoidCallback) closeThen) onOpenStop,
    VoidCallback? onContinue});
class CourseBoardPage extends StatelessWidget { static const pageKey = 'course-board-page'; }
```

- [ ] **Step 1: Write the failing tests.** Controller: after `selectLevel('A2')`, `showCurrentLevel()` sets `selectedCefr` back to the current stop's level. Page: opens on the current stop's level with `CourseGooseStep.stepKey` of the current stop visible on a 390×844 screen for a level whose current stop is the 10th (it is scrolled to); has an app bar titled `coursePathTitle` and a back button that pops it; `onContinue` from the board's continue chip pops the page, then calls the callback (page gone, callback called once); the level swiped to on the page is not kept after `showCurrentLevel()`.
- [ ] **Step 2: Run, expect FAIL.**
- [ ] **Step 3: Implement.** `showCourseBoardPage` calls `controller.showCurrentLevel()`, then pushes a `MaterialPageRoute` with a `Scaffold` (app bar + `AppSnackbarHost` + `ListenableBuilder` on the controller + a scroll view holding `CourseLevelPathCard`). After the first frame it calls `Scrollable.ensureVisible(hereKey.currentContext!, alignment: 0.35)` when the key has a context. `closeThen(action)` pops the page's route, then runs `action`.
- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit** — "Course: the goose board on its own page, opened on the current stop".

### Task 7: The Course hub on the shared layout

**Files:**
- Modify: `app/lib/src/features/course/presentation/screens/course_screen.dart`
- Delete: `app/lib/src/features/course/presentation/widgets/board/course_loading_placeholder.dart`, `app/test/features/course/board/course_loading_placeholder_test.dart`
- Test: `app/test/features/course/course_screen_test.dart`

**Interfaces:**
- Consumes: everything above.
- `CourseScreen.listKey` now keys the `LearnHubScrollView` (`scrollKey: CourseScreen.listKey`); `scrollToTop` keeps working on it.

- [ ] **Step 1: Update the tests first.**
  - Add a helper `Future<void> openBoard(WidgetTester tester)` that taps `CoursePathStrip.stripKey` and settles. Every existing test that taps a `CourseGooseStep` or the continue chip calls it first. Tests that then start a lesson also expect `CourseBoardPage.pageKey` to be gone and `CourseScreen.lessonKey` to be shown.
  - `shows the board…` becomes: the hub shows the strip with `'A1 · stop 1 of 2'`, the bins chart (`LeitnerDistributionCard`), and `Review 1 card`; the goose steps are found only after `openBoard`.
  - `while the board loads` expects `LearnHubLoadingPlaceholder.keyName`.
  - New: `the bins count the theory cards` — bin 1 and bin 2 each hold one card in the chart.
  - New: `a bin lists its cards; a locked one does not open` — tap bin 0, the sheet lists a card of the current stop and a card of a later stop shown locked; tapping the open one shows the card preview.
  - New: `an empty bin opens nothing` — tap a bin with count 0, no `CourseBinSheet.sheetKey`.
  - New: `a stop's Learn on the board page starts the lesson on the tab` — open the board, open the current stop, tap `CourseStopSheet.learnKey`: page and sheet gone, lesson on screen.
- [ ] **Step 2: Run, expect FAIL:** `cd app && flutter test test/features/course/course_screen_test.dart`
- [ ] **Step 3: Implement.** The hub's children: greeting (`HubGreeting` padded 16, 12, 16, 0) as `header`; the notes and placeholder as now, but the placeholder is `LearnHubLoadingPlaceholder`; with a board, `LearnHubLayout(sessionCards: CourseLessonStartCard(...), strip: CoursePathStrip(window: courseStripWindow(...)!, isLocked: path.isLocked, onTap: _openBoard), chart: LeitnerDistributionCard(distribution: courseLeitnerDistribution(board), userId: user.id, onBinTap: _openBin, countsRefreshing: _afterLesson != null))`. `_openBin` returns early for `count == 0`, else `showCourseBinSheet(... cards: courseBinCards(board, bin.bin), isLocked: (c) => path.isCardLocked(c.id), onOpenCard: _open)`. `_openBoard` calls `showCourseBoardPage(context, controller: _controller, onOpenStop: ..., onContinue: ...)`. Lesson-starting paths (`_continue`, a practice stop, a stop sheet's Learn) run through `closeThen`. Remove the inline `CourseLevelPathCard` and `CoursePathSubtitle` from the hub, and delete `CourseLoadingPlaceholder` and its test (nothing else uses it).
- [ ] **Step 4: Run, expect PASS**, then all course tests: `cd app && flutter test test/features/course/`
- [ ] **Step 5: Commit** — "Course tab: the Learn hub's layout, with the path strip and theory bins; the board on its own page".

### Task 8: Whole-change checks and push

- [ ] **Step 1:** `make api-test` → passes with the coverage floor.
- [ ] **Step 2:** `cd app && flutter analyze --no-fatal-infos && flutter test` → no errors, all pass.
- [ ] **Step 3:** `make prepush` → file sizes and lint pass.
- [ ] **Step 4:** Run the app against staging (`make run-app`) on a phone-sized simulator: both hubs fit one screen; the strip opens the board on the current stop; a theory bin opens its sheet. Screenshot each hub.
- [ ] **Step 5:** `git push origin development` (staging deploys it; production waits for `make promote`).
