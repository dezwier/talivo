# Offline Rules and Symbols Lessons Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rules (the Course) and Symbols start New, Review and Practice lessons without a connection, from the board and cards kept on the device.

**Architecture:** Both subjects already build their lessons on the phone from a board, so neither needs packs. Three pieces plan 1 built inside the Words code become shared (the "may I fetch now" rule, the clip store, the offline note), one generic controller keeps a board (show the kept one, then the API's), and Rules and Symbols are two thin uses of it. After a lesson the kept board is patched on the device; it is not fetched again while that lesson waits to be sent.

**Tech Stack:** Flutter (`app/`, package `archipelago`), `ApiResponseCache` (files per user), `LessonOutboxStore` / `LessonService`, `LemmaAudioService.playResolved`, ML Kit handwriting (`MlKitHandwritingReader`).

**Spec:** `docs/superpowers/specs/2027-01-01-offline-design.md` (sections "Course lessons", "Symbol lessons", "Languages"). Plan 1: `docs/superpowers/plans/2027-01-01-offline-word-lessons.md`.

## Global Constraints

- One rule: try the network; when it cannot be reached, use what is on the device, of any age. What is kept shows at once; the API's answer replaces it when it comes. Nothing waits on a request that hangs before a kept lesson can start.
- Nothing about lessons is fetched (boards, card bodies) while the signed-in user has a lesson saved in the last 24 hours waiting in the outbox after a send attempt: the API would answer with the state from before that lesson.
- A lesson answered is never lost and never counted twice. The outbox and drafts stay as they are.
- Online with a working connection, nothing is slower or heavier than now: a Rules lesson whose cards are kept starts with no request; one whose cards are not kept fetches them as now.
- Sizes: the bodies kept for Rules are the next 20 new cards, up to 50 due cards and up to 100 practice cards; `/course/review` takes at most 30 ids a request. Symbols clips fetched ahead: the next 20 new, up to 50 due, up to 100 in practice.
- Files are per user and per language pair: `course_board_<native>_<learning>`, `course_cards_<native>_<learning>`, `symbols_board_<native>_<learning>` (names for `ApiResponseCache`, lower-case codes). A language switch deletes nothing.
- The strings `offlineNote` and `needsConnection` exist (plan 1, 9 locales); no new strings.
- The API (`api/`) is not changed.
- `AGENTS.md`: `presentation -> domain <- data`; `*_store.dart` and `*_service.dart` in `features/<f>/data/`; files of at most 800 lines; no new suffixes; `presentation/` does not construct `ApiClient`.
- `app/pubspec.lock` is never committed. Commit by explicit paths. Push `development` only.

## Decisions that differ from the spec

- **Example audio of Rules cards is not fetched ahead.** The API gives an example's clip only through a request that also makes it (text-to-speech), and cannot say which exist. A clip is kept on the device once it was played; one never played needs a connection.
- **An unfiltered Review of Rules asks the first 10 due cards in board order**, picked on the phone (today the server picks 10 of what is due). This is what lets it start from kept cards.
- **The kept board is patched when a lesson's answers go to the outbox** (finish, leave with save, abandon), not per answer. A lesson killed half-way offline is offered again until the next board load; the API ignores the repeated answers for the bins.

## Review Focus

1. A lesson is finished offline, the app is closed and opened offline: its new cards are in the deck, its reviewed cards are not due, and they are not offered again.
2. Back online with that lesson still waiting (the API refuses it): the board is not fetched, so the patched one stays; once sent, the board loads.
3. A kept board or cards file that cannot be read (cut off, an older shape): treated as absent; the hub shows its loading or failed state, never a crash.
4. Another user signs in on the same device, or the language pair changes while a load runs: nothing of the first shows.
5. A Rules lesson where only some of its cards are kept and the request for the rest fails: it starts with the kept ones; with none kept it fails as now.

Each has a test in the task that owns the code (Tasks 3, 2, 2, 2 and 4).

## File map

| File | Role |
|---|---|
| `lib/src/features/learn/data/lesson_service.dart` | modified: `LessonService.mayFetch` |
| `lib/src/features/learn/presentation/controllers/learn_controller_packs.dart` | modified: `_outboxSent` uses it |
| `lib/src/features/shared/data/clip_store.dart` | new: `ClipStore`, from `LemmaClipStore` (deleted) |
| `lib/src/features/dictionary/data/lemma_audio_service.dart` | modified: uses `ClipStore`; `playResolved(keepAs:)` |
| `lib/src/common_widgets/offline_note.dart` | new: `OfflineNote`, from `lesson_start_widget.dart` |
| `lib/src/features/shared/presentation/controllers/kept_board_controller.dart` | new: `KeptBoardController<B>` |
| `lib/src/features/course/presentation/controllers/course_controller.dart` | modified: extends it |
| `lib/src/features/symbols/presentation/controllers/symbols_controller.dart` | modified: extends it |
| `lib/src/features/course/data/course_service.dart` | modified: kept board, kept cards, patch |
| `lib/src/features/symbols/data/symbols_service.dart` | modified: kept board, patch |
| `lib/src/features/course/data/theory_card_store.dart` | new: the kept card bodies |
| `lib/src/features/course/domain/course_lesson_plan.dart` | modified: `freshCardIds`, `dueCardIds`, `courseCardIdsToKeep` |
| `lib/src/features/course/presentation/controllers/course_lesson_controller.dart` | modified: starts from kept cards; patches the board |
| `lib/src/features/symbols/presentation/controllers/symbol_lesson_controller.dart` | modified: patches the board |
| `lib/src/features/symbols/data/symbol_audio_service.dart` | modified: keeps clips; `keepAhead` |
| `lib/src/features/course/data/example_audio_service.dart` | modified: keeps clips |
| `course_screen.dart`, `symbols_screen.dart`, `theory_card_preview.dart`, `course_reset_row.dart` | modified: note, kept card, reset offline |

Paths are under `app/`. Tests mirror them under `app/test/`.

---

### Task 1: The shared pieces, out of the Words code

**Files:**
- Modify: `lib/src/features/learn/data/lesson_service.dart`, `lib/src/features/learn/presentation/controllers/learn_controller_packs.dart`
- Create: `lib/src/features/shared/data/clip_store.dart`; delete `lib/src/features/dictionary/data/lemma_clip_store.dart`
- Modify: `lib/src/features/dictionary/data/lemma_audio_service.dart`, `test/flutter_test_config.dart`
- Create: `lib/src/common_widgets/offline_note.dart`; modify `lib/src/features/learn/presentation/widgets/lesson_start_widget.dart`
- Test: `test/features/learn/lesson_service_may_fetch_test.dart`, `test/features/shared/data/clip_store_test.dart` (moved from `test/features/dictionary/lemma_clip_store_test.dart`), `test/features/dictionary/lemma_audio_clips_test.dart`, `test/common_widgets/offline_note_test.dart`

**Interfaces:**
- Produces:
  - `static Future<bool> LessonService.mayFetch(int userId, {void Function(int sent)? onSent})`: sends what waits (`sendPending`), calls `onSent` when lessons were taken, and answers true when no lesson of `userId` saved in the last `LessonService.outboxHoldsUpFor` (`Duration(hours: 24)`) is left. Never throws: false on an error.
  - `class ClipStore` with `static Future<Uint8List?> read(String name, {String? url})`, `static Future<void> write(String name, Uint8List bytes, {String url = ''})`, `static Future<void> remove(String name)`, `static String nameOf(String kind, String id)`, `@visibleForTesting static void debugUseDirectory(Directory? root)`. Folder `<app support>/clips/`, at most 1,000 clips, the least recently written go first, one clip per name with its link beside it (`<name>.mp3`, `<name>.url`), exactly the rules `LemmaClipStore` has now.
  - `ClipStore.nameOf(kind, id)` gives a file-safe name: `'${kind}_${digest(id)}'`, the digest being the 32-bit FNV-1a hex already in `filter_sheet_resource_cache.dart` (move it to `lib/src/utils/` as `stableDigest(String)` and use it from both).
  - `LemmaAudioService.playResolved(Future<String> Function() resolveUrl, {String? keepAs})`: with `keepAs` (a `ClipStore` name) the downloaded bytes are written under it with their link; a link that resolves and matches the kept one plays the kept bytes with no download; when `resolveUrl` or the download throws and a clip is kept under `keepAs`, that clip plays and nothing is thrown.
  - `class OfflineNote extends StatelessWidget` (`const OfflineNote({super.key})`): the row `lesson_start_widget.dart` shows now (`l10n.offlineNote`), shown only when `ConnectivityProvider.isOnline` is false, otherwise `SizedBox.shrink()`.

- [ ] **Step 1: Write the failing tests**

`lesson_service_may_fetch_test.dart` (use the outbox helpers of `learn_pack_top_up_test.dart`):

```dart
test('true with an empty outbox, and nothing is sent', () async {
  expect(await LessonService.mayFetch(7), isTrue);
  expect(sends, isEmpty);
});
test('false while a lesson saved an hour ago is refused', () async {
  await LessonOutboxStore.put(pendingLesson(userId: 7, savedAt: now.subtract(const Duration(hours: 1))));
  LessonService.send = (_) async => throw HttpException(500, 'no');
  expect(await LessonService.mayFetch(7), isFalse);
});
test('true when the only refused lesson was saved 25 hours ago', () async {
  await LessonOutboxStore.put(pendingLesson(userId: 7, savedAt: now.subtract(const Duration(hours: 25))));
  LessonService.send = (_) async => throw HttpException(500, 'no');
  expect(await LessonService.mayFetch(7), isTrue);
});
test('another user\'s waiting lesson does not count; onSent gets the number taken', () async {
  await LessonOutboxStore.put(pendingLesson(userId: 8));
  await LessonOutboxStore.put(pendingLesson(userId: 7));
  int? sent;
  expect(await LessonService.mayFetch(7, onSent: (n) => sent = n), isTrue);
  expect(sent, 1);
});
```

`clip_store_test.dart`: the existing `LemmaClipStore` tests, with names `ClipStore.nameOf('lemma', '12')`; add:

```dart
test('names are file-safe and the same in every run', () {
  expect(ClipStore.nameOf('symbol', 'ja|あ'), matches(RegExp(r'^symbol_[0-9a-f]{8}$')));
  expect(ClipStore.nameOf('symbol', 'ja|あ'), ClipStore.nameOf('symbol', 'ja|あ'));
  expect(ClipStore.nameOf('symbol', 'ja|あ'), isNot(ClipStore.nameOf('symbol', 'ja|い')));
});
```

`lemma_audio_clips_test.dart`, new group "a clip of no lemma":

```dart
test('kept under its name, then played offline when the link cannot be asked', () async {
  answerClipRequestsWith(bytesA);
  await LemmaAudioService.playResolved(() async => 'https://x/a.mp3?v=1', keepAs: 'symbol_1');
  failOnAnyRequest();
  await LemmaAudioService.playResolved(() async => throw const NetworkException('off'), keepAs: 'symbol_1');
  expect(playedBytes.last, bytesA);
});
test('without a kept clip the failure is thrown as now', () async {
  expect(LemmaAudioService.playResolved(() async => throw const NetworkException('off'), keepAs: 'symbol_2'),
      throwsA(isA<NetworkException>()));
});
test('another link downloads again and replaces the kept clip', () async { /* a.mp3?v=1 then ?v=2 */ });
```

`offline_note_test.dart`: shown with a fake `ConnectivityProvider` offline (finds `l10n.offlineNote`), absent online.

- [ ] **Step 2: Run them; they fail**

Run: `flutter test test/features/learn/lesson_service_may_fetch_test.dart test/features/shared/data/clip_store_test.dart test/common_widgets/offline_note_test.dart`
Expected: FAIL, `mayFetch`, `ClipStore` and `OfflineNote` are not defined.

- [ ] **Step 3: Implement**

- `LessonService.mayFetch`: the body of `_outboxSent` in `learn_controller_packs.dart`, moved; `_outboxSent` becomes `LessonService.mayFetch(user.id, onSent: (_) => _lessonCompletionNotifier.notifyLessonCompleted())`, and `_outboxHoldsUpFor` there is deleted.
- `ClipStore`: rename and move `LemmaClipStore` (keys become `String`; the index is a `Set<String>`); `LemmaAudioService` uses `ClipStore.nameOf('lemma', '$lemmaId')`. The folder name changes to `clips`; the old `lemma_clips` folder was never released, so nothing is migrated.
- `playResolved(keepAs:)` as the interface says; `_clipBytes` (memory) stays.
- `OfflineNote`: move the row out of `lesson_start_widget.dart`, which then shows `const OfflineNote()`.

- [ ] **Step 4: Run the tests**

Run: `flutter test test/features/learn test/features/dictionary test/features/shared test/common_widgets`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add -- app/lib/src/features/learn app/lib/src/features/shared app/lib/src/features/dictionary app/lib/src/common_widgets app/lib/src/utils app/test
git commit -m "The fetch rule, the clip store and the offline note are shared by all subjects"
```

---

### Task 2: One controller keeps a board

**Files:**
- Create: `lib/src/features/shared/presentation/controllers/kept_board_controller.dart`
- Modify: `lib/src/features/course/presentation/controllers/course_controller.dart`, `lib/src/features/symbols/presentation/controllers/symbols_controller.dart`
- Modify: `lib/src/features/course/data/course_service.dart`, `lib/src/features/symbols/data/symbols_service.dart`
- Test: `test/features/shared/kept_board_controller_test.dart`, `test/features/course/course_service_test.dart`, `test/features/course/course_controller_test.dart`, `test/features/symbols/symbols_controller_test.dart` (new)

**Interfaces:**
- Consumes: `ApiResponseCache.get(name, userId)` / `set` / `remove` (no expiry passed), `LessonService.mayFetch`.
- Produces:
  - `CourseService.board({required nativeLanguage, required learningLanguage, int? userId})`: as now; with `userId` the answer's JSON is kept under `course_board_<native>_<learning>`.
  - `Future<CourseBoard?> CourseService.keptBoard({required int userId, required String nativeLanguage, required String learningLanguage})`: the kept board, null when none or unreadable. No request.
  - `SymbolsService.board(..., int? userId)` and `SymbolsService.keptBoard(...)`: the same, under `symbols_board_<native>_<learning>`.
  - `abstract class KeptBoardController<B> extends ChangeNotifier`:

```dart
abstract class KeptBoardController<B> extends ChangeNotifier {
  KeptBoardController({Future<bool> Function(int userId)? mayFetch});   // default LessonService.mayFetch

  Future<B?> readKept(int userId, String native, String learning);       // subclass: the service's keptBoard
  Future<B> fetch(int? userId, String native, String learning);          // subclass: the service's board
  @protected void boardChanged({required bool keepSelection}) {}         // subclass: levels, path, filter
  @protected void boardDropped() {}                                      // subclass: its own state back to empty

  B? get board;
  int? get userId;
  String? get nativeLanguage;
  String? get learningLanguage;
  bool get loading;        // a pair's first board loads and none is kept
  bool get failed;         // the last load failed and there is no board to show

  Future<void> setPair({int? userId, required String? nativeLanguage, required String? learningLanguage});
  Future<void> resume({int? userId, required String? nativeLanguage, required String? learningLanguage});
  Future<void> refresh({bool keepSelection = true});
  Future<void> showKept();   // reads the kept board again (after a patch) and shows it; no request
  void forgetUnless(int? userId);
}
```

  Behaviour, for both subjects: `setPair` for a new user or pair drops the old board, shows the kept one at once when there is one (`loading` false then), and fetches; the fetch replaces it. A fetch runs only when `mayFetch(userId)` answers true; otherwise the kept board stays and `failed` is false. A failed fetch keeps the board shown; `failed` is true only with no board. A load that ends after a newer one started, or after the user or pair changed, is dropped (the ticket both controllers have now). `resume` for the same user and pair refreshes; for another it is `setPair`.
  - `CourseController extends KeptBoardController<CourseBoard>` keeps `levels`, `path`, `selectedCefr`, `isEmpty`, `currentStop`, `restart()`, `showCurrentLevel()`, `selectLevel()`; `resume(..., restart:)` stays.
  - `SymbolsController extends KeptBoardController<SymbolBoard>` keeps `deckKeys`, `isFiltered`, `picked`, `deck`, `counts`, `selectDecks()`, `isEmpty`.

- [ ] **Step 1: Write the failing tests**

`kept_board_controller_test.dart`, with a small `_Boards extends KeptBoardController<String>` whose `readKept` and `fetch` are closures:

```dart
test('the kept board shows before the request answers, then the answer replaces it', () async {
  final gate = Completer<String>();
  final c = boards(kept: 'old', fetch: () => gate.future);
  final setting = c.setPair(userId: 7, nativeLanguage: 'en', learningLanguage: 'fr');
  await pumpEventQueue();
  expect(c.board, 'old');
  expect(c.loading, isFalse);
  gate.complete('new');
  await setting;
  expect(c.board, 'new');
});
test('nothing is fetched while a lesson waits to be sent', () async {
  var fetched = 0;
  final c = boards(kept: 'old', fetch: () async { fetched++; return 'new'; }, mayFetch: (_) async => false);
  await c.setPair(userId: 7, nativeLanguage: 'en', learningLanguage: 'fr');
  expect(c.board, 'old');
  expect(fetched, 0);
  expect(c.failed, isFalse);
});
test('a failed request keeps the kept board; with none kept it has failed', () async { /* both halves */ });
test('a slow answer for the previous pair never lands on the new one', () async { /* two gates */ });
test('forgetUnless drops the board of a user who signed out; a load still running does not land', () async {});
test('showKept reads the file again and makes no request', () async {});
test('an unreadable kept board counts as none', () async { /* readKept throws */ });
```

`course_service_test.dart`: `board(userId: 7)` then `keptBoard(userId: 7)` gives the same steps; `keptBoard` for user 8 or another pair is null; a file holding `'x'` gives null.

The existing `course_controller_test.dart` and `symbols_screen_test.dart` pass unchanged apart from fakes gaining `keptBoard`. `symbols_controller_test.dart` (new): the deck filter survives a refresh; `counts` follow the picked decks.

- [ ] **Step 2: Run them; they fail**

Run: `flutter test test/features/shared/kept_board_controller_test.dart test/features/course/course_service_test.dart`
Expected: FAIL, `KeptBoardController` and `keptBoard` are not defined.

- [ ] **Step 3: Implement**

The base class holds what the two controllers have twice now (user, pair, ticket, `_reset`, `_same`, `_code`, `_load`, `_notify`, `dispose`); each subclass keeps only its own state and the two one-line overrides. The services keep the raw JSON map, so no model needs a `toJson`. The screens pass nothing new: the controllers already get the user id in `setPair` and `resume`.

- [ ] **Step 4: Run the tests**

Run: `flutter test test/features/shared test/features/course test/features/symbols`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add -- app/lib/src/features/shared app/lib/src/features/course app/lib/src/features/symbols app/test
git commit -m "Rules and Symbols keep their board on the device, through one controller"
```

---

### Task 3: The kept board follows a lesson

**Files:**
- Modify: `lib/src/features/course/data/course_service.dart`, `lib/src/features/symbols/data/symbols_service.dart`
- Modify: `lib/src/features/course/presentation/controllers/course_lesson_controller.dart`, `lib/src/features/symbols/presentation/controllers/symbol_lesson_controller.dart`
- Modify: `lib/src/features/course/presentation/screens/course_screen.dart`, `lib/src/features/symbols/presentation/screens/symbols_screen.dart`
- Test: `test/features/course/course_service_test.dart`, `test/features/symbols/symbols_service_test.dart` (new), `test/features/course/course_lesson_controller_test.dart`, `test/features/course/course_screen_test.dart`, `test/features/symbols/symbols_screen_test.dart`

**Interfaces:**
- Consumes: `keptBoard`, `KeptBoardController.showKept` and `refresh` (Task 2).
- Produces:
  - `Future<void> CourseService.patchKeptBoard({required int userId, required String nativeLanguage, required String learningLanguage, Set<int> learned = const {}, Set<int> reviewed = const {}})`: in the kept JSON, a step whose `id` is in `learned` gets `in_deck: true`, `leitner_bin: 1`, `due: false`; one in `reviewed` gets `due: false`. No kept board: nothing. Never throws.
  - `Future<void> SymbolsService.patchKeptBoard({required int userId, required String nativeLanguage, required String learningLanguage, Set<String> learned = const {}, Set<String> reviewed = const {}})`: the same for symbols, found by `key` under `decks[].groups[].symbols[]`.
  - Both lesson controllers get a public field `onAnswersKept`: `Future<void> Function({required Set<int> learned, required Set<int> reviewed})?` in `CourseLessonController`, the same with `Set<String>` in `SymbolLessonController`. The controller passes the ids of what was answered (Rules: `theoryAnswers.map((a) => a.cardId)`; Symbols: `symbolAnswers.map((a) => a.symbolKey)`) as `learned` for a New lesson and as `reviewed` for a Review; a Practice does not call it. It is called once per lesson, right after the answers are handed to the outbox: in `finish`, `leave(save: true)` and `abandon` (when active), and never when nothing was answered.
  - The screens wire it: patch through the service, then `controller.showKept()`, then `controller.refresh()` (which fetches only when the lesson was taken).

- [ ] **Step 1: Write the failing tests**

```dart
// course_service_test.dart
test('a learned card is in the deck and not due; a reviewed one is no longer due', () async {
  await service.board(nativeLanguage: 'en', learningLanguage: 'fr', userId: 7);   // steps 1 fresh, 2 due
  await service.patchKeptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'fr', learned: {1}, reviewed: {2});
  final steps = (await service.keptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'fr'))!.steps;
  expect((steps[0].inDeck, steps[0].leitnerBin, steps[0].due), (true, 1, false));
  expect(steps[1].due, isFalse);
});
test('without a kept board a patch does nothing and does not throw', () async {});

// course_lesson_controller_test.dart
test('a finished New lesson reports its cards as learned, once', () async {});
test('a Review reports them as reviewed; a Practice reports nothing', () async {});
test('leaving without save reports nothing; abandon reports what was answered', () async {});

// course_screen_test.dart: Review Focus 1 and 2
testWidgets('a lesson finished offline: after a restart offline its cards are not offered again', (tester) async {
  // kept board: card 1 fresh, card 2 due; every request fails; do the New lesson of card 1;
  // pump a new screen: New offers nothing for card 1, the deck count is one higher.
});
testWidgets('online with that lesson still refused, the board is not fetched; once taken, it is', (tester) async {
  // LessonService.send throws HttpException(500) → no GET /course; then send succeeds, resume → one GET /course.
});
```

`symbols_service_test.dart` and `symbols_screen_test.dart`: the same four cases with symbol keys.

- [ ] **Step 2: Run them; they fail**

Run: `flutter test test/features/course/course_service_test.dart test/features/course/course_lesson_controller_test.dart`
Expected: FAIL, `patchKeptBoard` and `onAnswersKept` are not defined.

- [ ] **Step 3: Implement**

`patchKeptBoard` reads the kept JSON with `ApiResponseCache.get`, changes the matching maps and writes it back with `set`. The screens' existing `await _controller.refresh()` after a lesson (`course_screen.dart` about lines 240 and 482, `symbols_screen.dart` about line 224) stays; the patch and `showKept()` go before it.

- [ ] **Step 4: Run the tests**

Run: `flutter test test/features/course test/features/symbols`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add -- app/lib/src/features/course app/lib/src/features/symbols app/test/features/course app/test/features/symbols
git commit -m "The kept board of Rules and Symbols follows a lesson done without a connection"
```

---

### Task 4: Rules lessons start from kept cards

**Files:**
- Create: `lib/src/features/course/data/theory_card_store.dart`
- Modify: `lib/src/features/course/data/course_service.dart`, `lib/src/features/course/domain/course_lesson_plan.dart`
- Modify: `lib/src/features/course/presentation/controllers/course_lesson_controller.dart`, `lib/src/features/course/presentation/screens/course_screen.dart`, `lib/src/features/course/presentation/widgets/theory_card_preview.dart`
- Test: `test/features/course/theory_card_store_test.dart`, `test/features/course/course_lesson_plan_test.dart`, `test/features/course/course_lesson_controller_test.dart`, `test/features/course/theory_cards_screen_test.dart`

**Interfaces:**
- Consumes: `LessonService.mayFetch`, `ApiResponseCache`.
- Produces:
  - `CourseLessonCounts.freshCardIds` (`List<int>`, the cards with content not in the deck, in board order, under the filter) and `CourseLessonCounts.dueCardIds` (`List<int>`, always filled; `reviewCardIds` stays null without a filter).
  - `List<int> courseCardIdsToKeep(CourseLessonCounts counts)`: the first 20 of `freshCardIds`, the first 50 of `dueCardIds`, the first 100 of `practiceCardIds`, without doubles, in that order.
  - `class TheoryCardStore` with `static Future<Map<int, TheoryCard>> read({required int userId, required String nativeLanguage, required String learningLanguage})` (empty when none or unreadable; a card that cannot be parsed is left out), `static Future<void> put({..., required List<Map<String, dynamic>> cards, Set<int>? only})` (adds or replaces these cards; with `only`, cards whose id is not in it are dropped from the file) and `static Future<DateTime?> writtenAt({...})`. File `course_cards_<native>_<learning>`, holding `{'written_at': iso, 'cards': {id: json}}`.
  - `Future<List<Map<String, dynamic>>> CourseService.reviewJson({...same parameters as review})`; `review` maps it to `TheoryCard`s.
  - `Future<void> CourseService.keepCards({required int userId, required String nativeLanguage, required String learningLanguage, required List<int> ids, bool again = false})`: fetches by ids, 30 a request, one request after another, with `max_n` the number of ids in the request, and puts them in the store with `only: ids.toSet()` when the whole set was asked. Without `again` only ids not in the store are fetched, unless the file is more than 24 hours old, then all. It stops at the first failed request, keeping what it has. Nothing when `LessonService.mayFetch(userId)` is false. Never throws.
  - `CourseLessonController.start` takes `required int? userId`. The ids: New `counts.newCardIds`; Review `counts.reviewCardIds ?? counts.dueCardIds.take(courseQuestionLessonSize)`; Practice as now. The cards: those kept for the ids; the ids not kept are fetched as now (`review(cardIds: missing, maxN: missing.length)`, with `dueOnly: true` for a Review); when that request fails the lesson starts with the kept ones, and fails only when none is kept. All ids kept: no request.
  - After a lesson the API took (`recorded` true), the screen calls `keepCards(ids: askedIds, again: true)`: the cards get their next question.
  - `TheoryCardPreview`: when `service.card(id)` throws, the kept card of that id is shown when there is one.

- [ ] **Step 1: Write the failing tests**

```dart
// course_lesson_plan_test.dart
test('the cards to keep: 20 new, 50 due, 100 in practice, no doubles', () {
  final counts = CourseLessonCounts.of(levelsWith(fresh: 30, due: 60, practice: 120));
  final ids = courseCardIdsToKeep(counts);
  expect(ids.length, 170);
  expect(ids.toSet().length, 170);
  expect(ids.take(20), counts.freshCardIds.take(20));
});

// theory_card_store_test.dart
test('cards are kept per user and pair; another user reads none', () async {});
test('put with only drops the cards that are not in it', () async {});
test('a file that cannot be read gives no cards', () async {});

// course_service_test.dart
test('keepCards asks 30 ids a request and only the ids not kept', () async {
  await service.keepCards(userId: 7, nativeLanguage: 'en', learningLanguage: 'fr', ids: [for (var i = 1; i <= 70; i++) i]);
  expect(posted.map((b) => (b['card_ids'] as List).length), [30, 30, 10]);
  posted.clear();
  await service.keepCards(userId: 7, nativeLanguage: 'en', learningLanguage: 'fr', ids: [for (var i = 1; i <= 72; i++) i]);
  expect(posted.single['card_ids'], [71, 72]);
});
test('a failed request keeps what came before it', () async {});
test('nothing is asked while a lesson waits to be sent', () async {});

// course_lesson_controller_test.dart
test('with every card kept a lesson starts with no request', () async {});
test('an unfiltered Review asks the first 10 due cards of the board', () async {});
test('some cards kept and the request for the rest fails: it starts with the kept ones', () async {});   // Review Focus 5
test('no card kept and the request fails: failed', () async {});
test('with no card kept and a connection, the cards are fetched as now (one request)', () async {});
```

`theory_cards_screen_test.dart`: with every request failing, a card whose body is kept opens; one not kept shows the existing failure.

- [ ] **Step 2: Run them; they fail**

Run: `flutter test test/features/course/theory_card_store_test.dart test/features/course/course_lesson_plan_test.dart`
Expected: FAIL, `TheoryCardStore` and `courseCardIdsToKeep` are not defined.

- [ ] **Step 3: Implement**

`CourseScreen` calls `keepCards(ids: courseCardIdsToKeep(counts))` un-awaited each time the controller shows a board that came from the API (not the kept one), for the unfiltered counts. The store keeps the raw card JSON.

- [ ] **Step 4: Run the tests**

Run: `flutter test test/features/course`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add -- app/lib/src/features/course app/test/features/course
git commit -m "Rules lessons start from the cards kept on the device"
```

---

### Task 5: Symbols sound and drawing without a connection; example clips kept

**Files:**
- Modify: `lib/src/features/symbols/data/symbol_audio_service.dart`, `lib/src/features/course/data/example_audio_service.dart`, `lib/src/features/symbols/presentation/screens/symbols_screen.dart`
- Test: `test/features/symbols/symbol_audio_service_test.dart` (new), `test/features/course/theory_example_audio_test.dart`

**Interfaces:**
- Consumes: `LemmaAudioService.playResolved(keepAs:)`, `ClipStore` (Task 1), `SymbolLessonCounts` (`newCards`, `dueCards`, `deckCards`), `MlKitHandwritingReader.instance.prepare`.
- Produces:
  - `typedef SymbolClipPlayer = Future<void> Function(Future<String> Function() resolveUrl, {String? keepAs})` and the same for `ExampleClipPlayer`.
  - `SymbolAudioService.play` passes `keepAs: ClipStore.nameOf('symbol', '$language|${card.key}')`; `ExampleAudioService.play` passes `keepAs: ClipStore.nameOf('example', '$cardId|$index|$text')`.
  - `Future<void> SymbolAudioService.keepAhead(SymbolLessonCounts counts, {required String learningLanguage})`: for the first 20 of `counts.newCards`, the first 50 of `dueCards` and the first 100 of the practice cards (as `symbolLessonCards(SymbolLessonKind.practice, ...)` reads them, before its random pick), not silent, without doubles and not kept yet: asks the link and downloads the clip into `ClipStore`, one after another. Stops at the first failure. Never throws. It downloads through an injectable `Future<Uint8List> Function(String url)` (default `ApiClient().getBytesFromUrl(url, skipAuth: true)`), so nothing is played.
  - `SymbolsScreen`, each time the controller shows a board that came from the API: `keepAhead(...)` and `MlKitHandwritingReader.instance.prepare(board.learningLanguage)`, both un-awaited. The lesson's own `prepare` at its start stays.

- [ ] **Step 1: Write the failing tests**

```dart
// symbol_audio_service_test.dart
test('play keeps the clip under the symbol\'s name', () async {
  String? kept;
  final audio = SymbolAudioService(service: fakeSymbols(url: '/a.mp3'), player: (resolve, {keepAs}) async { kept = keepAs; });
  await audio.play(card('あ'), learningLanguage: 'ja');
  expect(kept, ClipStore.nameOf('symbol', 'ja|あ'));
});
test('keepAhead downloads the clips of the next lessons once, one after another', () async {
  await audio.keepAhead(countsWith(fresh: 25, due: 2, practice: 3), learningLanguage: 'ja');
  expect(downloaded.length, 25);            // 20 new + 2 due + 3 practice
  downloaded.clear();
  await audio.keepAhead(countsWith(fresh: 25, due: 2, practice: 3), learningLanguage: 'ja');
  expect(downloaded, isEmpty);
});
test('a silent symbol is skipped; a failed download stops the rest and does not throw', () async {});
```

`theory_example_audio_test.dart`: `play` passes `keepAs` for the card, index and text.

- [ ] **Step 2: Run them; they fail**

Run: `flutter test test/features/symbols/symbol_audio_service_test.dart`
Expected: FAIL, `keepAhead` is not defined.

- [ ] **Step 3: Implement** as the interfaces say.

- [ ] **Step 4: Run the tests**

Run: `flutter test test/features/symbols test/features/course`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add -- app/lib/src/features/symbols app/lib/src/features/course/data/example_audio_service.dart app/test/features/symbols app/test/features/course
git commit -m "Symbols keep their sound and the drawing reader ahead; a played example clip is kept"
```

---

### Task 6: The two hubs offline

**Files:**
- Modify: `lib/src/features/course/presentation/screens/course_screen.dart`, `lib/src/features/symbols/presentation/screens/symbols_screen.dart`, `lib/src/features/course/presentation/widgets/course_reset_row.dart`
- Test: `test/features/course/course_screen_test.dart`, `test/features/symbols/symbols_screen_test.dart`, `test/features/course/course_reset_row_test.dart`

**Interfaces:**
- Consumes: `OfflineNote` (Task 1), `ConnectivityProvider.isOnline`, `l10n.needsConnection`.
- Produces: no new API. Behaviour:
  - Both hubs show `const OfflineNote()` where the Words hub shows it (above the start cards).
  - Rules: when a start answers `CourseLessonStart.failed` and the device is offline, the message is `l10n.needsConnection` in place of the load failure.
  - The reset row's actions (start over, start the new version) are disabled offline with `l10n.needsConnection` as their note; online unchanged.
  - Pull-to-refresh and the retry buttons stay as they are: they refresh, which keeps the kept board when the request fails.
  - When the connection comes back (`ConnectivityProvider` goes from offline to online) and no lesson is on screen, each hub calls its controller's `refresh()` once.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('offline with a kept board: the note shows, and New, Review and Practice start', (tester) async {
  // kept board and kept cards, every request fails, connectivity offline
});
testWidgets('online the note is absent and the hub is as before', (tester) async {});
testWidgets('offline a start without kept cards says it needs a connection', (tester) async {});
testWidgets('the connection comes back: the board is fetched once', (tester) async {});
testWidgets('offline the reset actions are disabled', (tester) async {});
```

The Symbols screen gets the first, second and fourth.

- [ ] **Step 2: Run them; they fail**

Run: `flutter test test/features/course/course_screen_test.dart test/features/symbols/symbols_screen_test.dart`
Expected: FAIL, the note is not found.

- [ ] **Step 3: Implement** as above.

- [ ] **Step 4: Run the tests**

Run: `flutter test test/features/course test/features/symbols`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add -- app/lib/src/features/course app/lib/src/features/symbols app/test/features/course app/test/features/symbols
git commit -m "The Rules and Symbols hubs say when they are offline and start from what is kept"
```

---

### Task 7: The whole thing, on a phone

- [ ] **Step 1: All tests and checks**

Run from the repo root: `make app-test` then `make prepush`
Expected: all pass; no file over its line budget.

- [ ] **Step 2: On the iOS Simulator, against staging**

1. Sign in with a language that has Rules and Symbols, open each hub once and wait a minute, then turn the Mac's network off.
2. Rules: do a New lesson, a Review, and Practice three times. Each starts at once.
3. Symbols: the same; symbols speak; drawing is read by the phone.
4. Close the app and open it again, still offline: both hubs show the note, the lessons done are not offered again, the deck counts went up.
5. Network on: the note goes, each lesson done offline exists once on staging, and the boards match the server's.

- [ ] **Step 3: Push**

```bash
git push origin development
```

Report what was and was not checked in step 2.
