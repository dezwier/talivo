# Offline, plan 1: storage and word and phrase lessons

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Review, New and Practice lessons of Words and Phrases start without a connection, from packs of server-made lessons kept on the device, and their answers reach the API later.

**Architecture:** `ApiResponseCache` moves from SharedPreferences to one JSON file per entry and loses its default expiry. A `LessonPack` per mode, subject and language pair replaces the in-memory workout cache of `LearnController`: a lesson always starts from the pack, and the pack is topped up when connected and the outbox is empty. Audio clips are kept on disk.

**Tech Stack:** Flutter (Dart 3), `path_provider`, `flutter_cache_manager`, `connectivity_plus`, `shared_preferences` (outbox only), `flutter_test`. No API change.

**Spec:** `docs/superpowers/specs/2027-01-01-offline-design.md`. Read "What exists today" and "How (decided)" before any task. Plans 2 (Course and Symbols) and 3 (Cards) follow later.

## Global Constraints

- App code only, under `app/`. The API is not changed.
- Pack sizes: Review (`learned`) 50 cards in lessons of 10; New 20 cards in lessons of 4; Practice a pool of 100, a lesson is 20 drawn at random.
- A pack is topped up only when connected and the signed-in user has nothing in `LessonOutboxStore.pending()`.
- A pack is fetched again when it has less than one lesson left, is more than 24 hours old, or was fetched for other filters. Pull-to-refresh fetches all three.
- One way of starting a lesson: always from the pack. No request at lesson start when the pack has a lesson.
- Nothing kept for another language pair is deleted on a language switch.
- `AGENTS.md` rules: suffixes (`*_store.dart` for device storage, `*_service.dart` for network), `presentation -> domain <- data`, files of at most 800 lines, no new suffixes.
- Run tests from `app/`: `flutter test <path>`. All of them: `make app-test` from the repo root. Before pushing: `make prepush`.
- Commit each task by explicit paths (`git add -- <paths> && git commit -m "..." -- <paths>`); the working tree has the owner's uncommitted `app/pubspec.lock`, which stays out. Never `git pull --autostash`. Push `development` only, at the end.
- Translations are written by hand in the ARB files (`app/lib/src/l10n/app_*.arb`, see `docs/ADD_UI_LOCALE.md`); no model API is called for them.

## Review Focus

1. The app is closed in the middle of a top-up: the pack on disk is the old one or the new one, never a half-written one.
2. A pack file that cannot be read (cut off, an older shape): treated as no pack; the hub does not crash.
3. The app is closed in the middle of a lesson and opened again offline: that lesson is not offered again, and its answers are sent once.
4. One `generate-exercises` request of a top-up fails: the lessons made so far are kept; with none made, the old pack stays.
5. Another user signs in on the same device: nothing of the first user's packs or cache shows.

Each has a test in the task that owns the code (Tasks 1, 2, 4, 3 and 1).

## File map

| File | Role |
|---|---|
| `lib/src/features/shared/data/api_response_cache.dart` | modified: files, no default expiry |
| `lib/src/features/learn/domain/lesson_pack.dart` | new: the pack and its sizes |
| `lib/src/features/learn/data/lesson_pack_store.dart` | new: reads and writes packs |
| `lib/src/features/learn/data/lesson_pack_service.dart` | new: fetches a pack from the API |
| `lib/src/features/learn/presentation/controllers/learn_controller_packs.dart` | new part, replaces `learn_controller_workout_cache.dart` |
| `lib/src/features/learn/presentation/learn_workout_refresh_policy.dart` | deleted |
| `lib/src/features/dictionary/data/lemma_clip_store.dart` | new: audio clips on disk |
| `lib/src/features/dictionary/data/lemma_audio_service.dart` | modified: reads and writes the clip store |
| `lib/src/core/images/concept_image_cache.dart` | modified: limits, prefetch |
| `lib/src/features/learn/presentation/screens/learn_screen_*.dart` | modified: top-up moments, offline note |

---

### Task 1: The cache on files, without a default expiry

**Files:**
- Modify: `app/lib/src/features/shared/data/api_response_cache.dart`
- Modify: `app/lib/src/features/learn/presentation/widgets/learn_filter_script_trailing.dart`, `app/lib/src/common_widgets/filter_sheet/` callers named in the spec (language scripts 18 h, topic counts 10 min)
- Test: `app/test/features/shared/data/api_response_cache_test.dart` (create, or extend the one there)

**Interfaces:**
- Produces:
  - `Future<String?> get(String name, int? userId, {Duration? ttl})`: `ttl` null means any age.
  - `Future<void> set(String name, int? userId, Object payload)`, `Future<void> remove(String name, int? userId)` (new), `Future<void> clearForUser(int? userId)`, `Future<void> clearAll()`: unchanged meaning.
  - `@visibleForTesting static void debugUseDirectory(Directory? root)`: tests point the cache at a temp folder.
  - Files: `<application support>/api_cache/<userId or 0>/<name>.json`, holding `{"data": <string>, "ts": <ISO time>}` as now. `name` is made safe for a file name by replacing anything outside `[A-Za-z0-9_.-]` with `_`.

- [ ] **Step 1: Write the failing tests**

```dart
test('an entry is returned whatever its age when no ttl is given', () async {
  await cache.set('profile', 7, '{"a":1}');
  backdate('profile', 7, const Duration(days: 40)); // rewrites "ts" in the file
  expect(await cache.get('profile', 7), '{"a":1}');
  expect(await cache.get('profile', 7, ttl: const Duration(hours: 18)), isNull);
});

test('a file that cannot be read is no entry', () async {
  await cache.set('topics', 7, '{"a":1}');
  fileOf('topics', 7).writeAsStringSync('{"data": "{\\"a\\"');
  expect(await cache.get('topics', 7), isNull);
});

test('a write is whole or absent', () async {
  await cache.set('pack', 7, 'old');
  // set writes <name>.json.tmp and renames it: a leftover .tmp is never read
  File('${fileOf('pack', 7).path}.tmp').writeAsStringSync('half');
  expect(await cache.get('pack', 7), 'old');
});

test('one user sees nothing of another', () async {
  await cache.set('profile', 7, 'seven');
  expect(await cache.get('profile', 8), isNull);
  await cache.clearForUser(7);
  expect(await cache.get('profile', 7), isNull);
});

test('entries left in SharedPreferences are removed once', () async {
  SharedPreferences.setMockInitialValues({'api_cache_profile_7': 'x', 'lesson_outbox_v1': '[]'});
  await cache.get('profile', 7);
  final prefs = await SharedPreferences.getInstance();
  expect(prefs.getKeys(), {'lesson_outbox_v1'});
});
```

- [ ] **Step 2: Run them; expect failures**

Run: `flutter test test/features/shared/data/api_response_cache_test.dart`
Expected: FAIL (`debugUseDirectory` is not defined).

- [ ] **Step 3: Move the storage to files**

Keep every public method's name. `set` writes to `<file>.tmp` and renames. The three methods that scan SharedPreferences keys (`removeFilterTopicCountsForUser`, `removeGrammarBreakdownForLemma`, `_dictionaryCacheNamesForUser`) list the folder instead; `removeGrammarBreakdownForLemma` walks every user folder. The first call of any method removes the `api_cache_*` keys from SharedPreferences.

- [ ] **Step 4: The two filter-sheet callers fall back**

They keep their `ttl` (18 hours, 10 minutes). When the request they then make throws, they answer with `get(name, userId)` without a `ttl`. Add one test per caller: expired entry, request throws `NetworkException`, the kept value is returned.

- [ ] **Step 5: Run the tests of the cache and of its callers**

Run: `flutter test test/features/shared test/features/dictionary test/features/profile`
Expected: PASS. Tests that seeded `api_cache_*` through `SharedPreferences.setMockInitialValues` now seed through `cache.set` and `debugUseDirectory`.

- [ ] **Step 6: Commit** ("The API cache lives in files and no longer expires by itself")

---

### Task 2: The lesson pack and its store

**Files:**
- Create: `app/lib/src/features/learn/domain/lesson_pack.dart`
- Create: `app/lib/src/features/learn/data/lesson_pack_store.dart`
- Test: `app/test/features/learn/domain/lesson_pack_test.dart`, `app/test/features/learn/lesson_pack_store_test.dart`

**Interfaces:**
- Consumes: `ApiResponseCache.get/set/remove` (Task 1), `CardKind`.
- Produces:

```dart
/// How many cards a pack asks for, and how many make a lesson.
class LessonPackSize {
  final int cards;
  final int lesson;
  static LessonPackSize of(String cardMode); // learned 50/10, new 20/4, practice 100/20
}

/// One lesson of a pack, as the API sent it.
class PackLesson {
  final List<Map<String, dynamic>> concepts;
  final List<Map<String, dynamic>> exercises; // raw `/lessons/generate-exercises` items
}

class LessonPack {
  final String cardMode;            // 'learned' | 'new' | 'practice'
  final String scope;               // the filters it was fetched for
  final DateTime fetchedAt;
  final List<PackLesson> lessons;   // still to do; practice: the pool, cut in lessons
  final Map<String, dynamic> counts; // the `/lessons/generate` counts and native_language
  final int usedCards;              // cards of lessons taken out since fetchedAt

  bool get hasLesson;               // practice: the pool is not empty
  /// Less than one lesson left, older than 24 hours (or fetched in the future), or another scope.
  bool needsTopUp({required String scope, required DateTime now});
  /// The lesson to start: the first one; for practice, 20 exercises drawn from the whole pool.
  PackLesson? next({Random? random});
  /// Without its first lesson (practice: unchanged).
  LessonPack afterLessonUsed();
  /// `due_cards_count` of the fetch minus [usedCards], not below 0.
  int get dueCardsLeft;

  Map<String, dynamic> toJson();
  static LessonPack? fromJson(Object? json); // null for anything that is not a pack
}

class LessonPackStore {
  /// Cache name: `pack_<kind.name>_<cardMode>_<native>_<learning>`, lower case.
  static Future<LessonPack?> read({required int userId, required CardKind kind, required String cardMode, required String native, required String learning});
  static Future<void> write({required int userId, required CardKind kind, required String native, required String learning, required LessonPack pack});
}
```

- [ ] **Step 1: Write the failing tests**

```dart
test('sizes', () {
  expect((LessonPackSize.of('learned').cards, LessonPackSize.of('learned').lesson), (50, 10));
  expect((LessonPackSize.of('new').cards, LessonPackSize.of('new').lesson), (20, 4));
  expect((LessonPackSize.of('practice').cards, LessonPackSize.of('practice').lesson), (100, 20));
});

test('a review lesson is used once', () {
  final pack = packOf('learned', lessons: 3, cardsEach: 10, due: 34);
  final after = pack.afterLessonUsed();
  expect(after.lessons.length, 2);
  expect(after.next()!.exercises.first['id'], pack.lessons[1].exercises.first['id']);
  expect(after.dueCardsLeft, 24);
});

test('practice never runs out and draws 20 from the pool', () {
  final pack = packOf('practice', lessons: 5, cardsEach: 20);
  final lesson = pack.afterLessonUsed().next(random: Random(1))!;
  expect(lesson.exercises.length, 20);
  expect(lesson.exercises.map((e) => e['id']).toSet().length, 20);
  expect(lesson.concepts.length, 20);
  expect(pack.afterLessonUsed().lessons.length, 5);
});

test('a pool smaller than a lesson gives what it has', () {
  expect(packOf('practice', lessons: 1, cardsEach: 7).next()!.exercises.length, 7);
});

test('when a pack needs a top-up', () {
  final now = DateTime(2027, 1, 2, 12);
  final fresh = packOf('new', lessons: 2, cardsEach: 4, scope: 's', fetchedAt: now.subtract(const Duration(hours: 23)));
  expect(fresh.needsTopUp(scope: 's', now: now), isFalse);
  expect(fresh.needsTopUp(scope: 'other', now: now), isTrue);
  expect(packOf('new', lessons: 0, scope: 's', fetchedAt: now).needsTopUp(scope: 's', now: now), isTrue);
  expect(packOf('new', lessons: 2, scope: 's', fetchedAt: now.subtract(const Duration(hours: 25))).needsTopUp(scope: 's', now: now), isTrue);
  expect(packOf('new', lessons: 2, scope: 's', fetchedAt: now.add(const Duration(hours: 1))).needsTopUp(scope: 's', now: now), isTrue);
});

test('what is not a pack reads as none', () {
  expect(LessonPack.fromJson({'cardMode': 'new'}), isNull);
  expect(LessonPack.fromJson('x'), isNull);
  final pack = packOf('new', lessons: 2, cardsEach: 4);
  expect(LessonPack.fromJson(jsonDecode(jsonEncode(pack.toJson())))!.lessons.length, 2);
});

test('the store keeps a pack per subject, mode and language pair', () async {
  await LessonPackStore.write(userId: 7, kind: CardKind.words, native: 'en', learning: 'FR', pack: packOf('new', lessons: 2));
  expect(await LessonPackStore.read(userId: 7, kind: CardKind.words, cardMode: 'new', native: 'en', learning: 'fr'), isNotNull);
  expect(await LessonPackStore.read(userId: 7, kind: CardKind.sentences, cardMode: 'new', native: 'en', learning: 'fr'), isNull);
  expect(await LessonPackStore.read(userId: 7, kind: CardKind.words, cardMode: 'new', native: 'en', learning: 'es'), isNull);
});
```

- [ ] **Step 2: Run; expect FAIL** (`flutter test test/features/learn/domain/lesson_pack_test.dart test/features/learn/lesson_pack_store_test.dart`)
- [ ] **Step 3: Implement both files**
- [ ] **Step 4: Run; expect PASS**
- [ ] **Step 5: Commit** ("A lesson pack: the lessons a device keeps for one mode")

---

### Task 3: Fetching a pack

**Files:**
- Create: `app/lib/src/features/learn/data/lesson_pack_service.dart`
- Test: `app/test/features/learn/lesson_pack_service_test.dart`

**Interfaces:**
- Consumes: `LearnService.getNewCards(...)`, `LearnService.generateExercises(...)`, `LearnService.post` (replaced in tests), `LessonPack`, `LessonPackSize`.
- Produces:

```dart
/// What `LearnService.getNewCards` needs besides the mode and size: the controller fills it.
typedef PackRequest = Future<Map<String, dynamic>> Function({required String cardMode, required int maxN});

class LessonPackService {
  /// A new pack for [cardMode], or null when nothing could be fetched. Never throws.
  static Future<LessonPack?> fetch({required String cardMode, required String scope, required PackRequest request, DateTime? now});
}
```

Rules the tests pin:
- One `getNewCards` with `maxN` = the mode's `cards`.
- The concepts are cut into lessons of the mode's `lesson` size, in the order returned; the last lesson may be shorter.
- One `generateExercises` per lesson, one after another, with `cardMode` `'learned'` and `lessonFlow` `'practice_swipe'` for practice, as `_fetchWorkout` does now; `dueConceptIds` is passed to each.
- A failed `generateExercises` stops the fetch: the lessons made so far are the pack; with none, the result is null.
- No concepts: a pack with no lessons (so the hub knows nothing is due), not null.
- Exercises are kept as the maps the API sent.

- [ ] **Step 1: Write the failing tests**

```dart
test('a review pack asks 50 cards and cuts them in lessons of 10', () async {
  final calls = fakeApi(concepts: 34); // records bodies; answers generate and generate-exercises
  final pack = await LessonPackService.fetch(cardMode: 'learned', scope: 's', request: requestFor(calls));
  expect(calls.generate.single['max_n'], 50);
  expect(pack!.lessons.map((l) => l.concepts.length), [10, 10, 10, 4]);
  expect(calls.generateExercises.length, 4);
  expect(pack.counts['due_cards_count'], 34);
});

test('practice asks 100 with the swipe flow', () async {
  final calls = fakeApi(concepts: 100);
  await LessonPackService.fetch(cardMode: 'practice', scope: 's', request: requestFor(calls));
  expect(calls.generate.single['max_n'], 100);
  expect(calls.generateExercises.first['card_mode'], 'learned');
  expect(calls.generateExercises.first['lesson_flow'], 'practice_swipe');
});

test('a failed exercises request keeps the lessons made so far', () async {
  final calls = fakeApi(concepts: 20, failExercisesAt: 3);
  final pack = await LessonPackService.fetch(cardMode: 'new', scope: 's', request: requestFor(calls));
  expect(pack!.lessons.length, 2);
});

test('nothing made is no pack', () async {
  expect(await LessonPackService.fetch(cardMode: 'new', scope: 's', request: requestFor(fakeApi(concepts: 20, failExercisesAt: 1))), isNull);
  expect(await LessonPackService.fetch(cardMode: 'new', scope: 's', request: requestFor(fakeApi(failGenerate: true))), isNull);
});

test('nothing due is an empty pack', () async {
  final pack = await LessonPackService.fetch(cardMode: 'learned', scope: 's', request: requestFor(fakeApi(concepts: 0)));
  expect(pack!.lessons, isEmpty);
});
```

- [ ] **Step 2: Run; expect FAIL**
- [ ] **Step 3: Implement `LessonPackService.fetch`**
- [ ] **Step 4: Run; expect PASS**
- [ ] **Step 5: Commit** ("A pack is fetched as one batch of cards cut in lessons")

---

### Task 4: Lessons start from the pack

**Files:**
- Create: `app/lib/src/features/learn/presentation/controllers/learn_controller_packs.dart` (`part of 'learn_controller.dart'`)
- Delete: `app/lib/src/features/learn/presentation/controllers/learn_controller_workout_cache.dart`
- Modify: `learn_controller.dart` (fields, `finishLesson`, `dismissLesson`, `clearDisplayedStateForLanguageSwitch`, `_onAuthChanged`), `learn_controller_filters.dart` (its two `_clearWorkoutCache()` calls), `learn_lesson_results_helper.dart` (`saveDraft`), `learn_state_controller.dart` (`setCountsFrom`)
- Test: replace `app/test/features/learn/learn_workout_cache_test.dart` with `learn_controller_packs_test.dart`

**Interfaces:**
- Consumes: `LessonPack`, `LessonPackStore`, `LessonPackService.fetch`, `LearnControllerAudioHelper.playableExercises`.
- Produces (on `LearnController`, names the screen already calls stay):

```dart
/// Reads the three packs of the current user, subject and language pair from the device.
Future<void> loadPacks();
/// True when the [cardMode] pack has a lesson for the filters in use; puts it on the hub.
bool canStartLessonFromCurrentWorkout({required int cardsToLearn, required String cardMode});
/// The pack's lesson when there is one; otherwise one top-up of that mode, then the lesson.
Future<bool> generateWorkout({required int cardsToLearn, required String cardMode, bool preferCached = false});
/// Fetches the packs of [cardModes] that need it ([force]: all of them). See Task 5 for the guard.
Future<void> topUpPacks({Iterable<String> cardModes = const ['learned', 'new', 'practice'], bool force = false});
@visibleForTesting void debugSeedPackForTest(LessonPack pack);
```

Decisions:
- The three packs are held in memory in a map by mode and written through `LessonPackStore` on every change. `loadPacks` runs in `initialize`, after a language change and after a user change; a pack of another scope stays on disk but is not offered (`canStart...` is false).
- The scope is today's `_workoutScopeKey()` without the user and the two languages (they are in the file's place), with `getEffectiveWordTypes()` and `getEffectiveCardKinds()` added.
- Putting a lesson on the hub turns its raw exercises into `Exercise`s with `LearnControllerAudioHelper.playableExercises` (listening exercises are left out when the device is silent, decided now, not at fetch) and builds the `LoadedWorkout` from the pack's `counts`, with `dueCardsCount` = `pack.dueCardsLeft`.
- **A Review or New lesson leaves the pack at its first answer**, in the same place `saveDraft` is called: from then on its answers are safe in the outbox, so a closed app cannot offer it again. A lesson left without an answer stays in the pack. (The spec says "when it ends"; this is earlier and covers the closed app.) Practice never leaves.
- `_workoutGeneration`, `_staleWorkoutKeys`, `_workoutCache`, `_prefetchInFlight`, `invalidateWorkoutsForModes`, `invalidateAllWorkouts`, `prefetchWorkoutsForModes` and `loadNewCards` go. One in-flight top-up per mode is remembered so two moments do not fetch twice. The single-card lesson (`conceptId`, near the end of `learn_controller.dart`) stays as it is: it needs a connection.
- A language change no longer clears anything kept: `_clearWorkoutCache()` becomes `loadPacks()`.

- [ ] **Step 1: Write the failing tests**

```dart
test('a lesson starts from the pack without a request', () async {
  LearnService.post = (path, body) => fail('no request at lesson start');
  controller.debugSeedPackForTest(packOf('learned', lessons: 2, cardsEach: 10, scope: controller.debugScope));
  expect(controller.canStartLessonFromCurrentWorkout(cardsToLearn: 10, cardMode: 'learned'), isTrue);
  expect(controller.startLesson(), isTrue);
  expect(controller.exercises.length, 10);
});

test('a pack of other filters is not offered', () {
  controller.debugSeedPackForTest(packOf('new', lessons: 2, scope: 'other'));
  expect(controller.canStartLessonFromCurrentWorkout(cardsToLearn: 4, cardMode: 'new'), isFalse);
});

test('a review lesson leaves the pack at its first answer, and stays gone after a restart', () async {
  controller.debugSeedPackForTest(packOf('learned', lessons: 2, cardsEach: 10, scope: controller.debugScope));
  startAndAnswerOne(controller, cardMode: 'learned');
  final kept = await LessonPackStore.read(userId: 7, kind: CardKind.words, cardMode: 'learned', native: 'en', learning: 'fr');
  expect(kept!.lessons.length, 1);
  final restarted = newController();           // as after the app was closed
  await restarted.loadPacks();
  restarted.canStartLessonFromCurrentWorkout(cardsToLearn: 10, cardMode: 'learned');
  expect(restarted.exercises.first.id, isNot(firstExerciseIdOfUsedLesson));
});

test('a lesson left without an answer is still there', () async {
  controller.debugSeedPackForTest(packOf('new', lessons: 2, cardsEach: 4, scope: controller.debugScope));
  controller.canStartLessonFromCurrentWorkout(cardsToLearn: 4, cardMode: 'new');
  controller.startLesson();
  await controller.dismissLesson();
  expect((await readPack('new'))!.lessons.length, 2);
});

test('practice starts again and again', () async {
  controller.debugSeedPackForTest(packOf('practice', lessons: 5, cardsEach: 20, scope: controller.debugScope));
  for (var i = 0; i < 3; i++) {
    expect(controller.canStartLessonFromCurrentWorkout(cardsToLearn: 20, cardMode: 'practice'), isTrue);
    startAndAnswerOne(controller, cardMode: 'practice');
    await controller.finishLesson();
    controller.dismissReportCard();
  }
});

test('the due count is the fetch\'s minus the cards used', () {
  controller.debugSeedPackForTest(packOf('learned', lessons: 2, cardsEach: 10, due: 34, scope: controller.debugScope));
  startAndAnswerOne(controller, cardMode: 'learned');
  expect(controller.dueCardsCount, 24);
});

test('switching language keeps the other pair\'s pack on the device', () async {
  controller.debugSeedPackForTest(packOf('learned', lessons: 2, scope: controller.debugScope));
  await switchLearningLanguage('es');
  expect(await LessonPackStore.read(userId: 7, kind: CardKind.words, cardMode: 'learned', native: 'en', learning: 'fr'), isNotNull);
  expect(controller.canStartLessonFromCurrentWorkout(cardsToLearn: 10, cardMode: 'learned'), isFalse);
});
```

- [ ] **Step 2: Run; expect FAIL** (`flutter test test/features/learn/learn_controller_packs_test.dart`)
- [ ] **Step 3: Write the part and remove the old one**; the screen keeps compiling through the kept names. Calls to the removed `prefetchWorkoutsForModes`/`invalidate*` in `learn_screen_*` become `topUpPacks(...)` with the same modes for now (Task 5 settles them).
- [ ] **Step 4: Run the Learn tests**

Run: `flutter test test/features/learn test/app_home_phrases_test.dart`
Expected: PASS. Update tests that seeded the old cache (`debugSeedWorkoutCacheForTest`) to seed a pack.

- [ ] **Step 5: Commit** ("Lessons start from the pack kept on the device")

---

### Task 5: Topping up, and when

**Files:**
- Modify: `learn_controller_packs.dart` (`topUpPacks`), `learn_controller.dart` (`sendSavedLessons`)
- Modify: `app/lib/src/features/learn/presentation/screens/learn_screen_workout_refresh_coordinator.dart`, `learn_screen_refresh_coordinator.dart`, `learn_screen_listeners.dart`, `learn_screen_state.dart`
- Delete: `app/lib/src/features/learn/presentation/learn_workout_refresh_policy.dart`, `app/test/features/learn/learn_workout_refresh_policy_test.dart`
- Test: `app/test/features/learn/learn_pack_top_up_test.dart`; adjust `learn_due_count_refresh_test.dart`

**Interfaces:**
- Consumes: `LessonOutboxStore.pending()`, `LessonService.sendPending(userId)`, `ConnectivityProvider.isOnline`, `LessonPack.needsTopUp`.
- Produces: `topUpPacks` with the guard below. `_runWorkoutRefresh(trigger)` keeps its name and its `LearnWorkoutRefreshTrigger` enum (moved into the coordinator file), and is reduced to `topUpPacks(force: trigger == pullToRefresh)`.

`topUpPacks`, in this order:
1. No user or no learning language: return.
2. `await LessonService.sendPending(user.id)`; if `LessonOutboxStore.pending()` still has a lesson of this user: return (nothing is fetched).
3. For each mode, `learned` first, one after another: skip it unless `force` or `pack == null` or `pack.needsTopUp(scope, now)`; skip while a lesson of that mode is on screen; `LessonPackService.fetch`; a null result leaves the old pack; otherwise write it and, when no lesson is on screen and the mode is `learned`, put it on the hub as `_applyLearnedWorkoutToHubIfReady` did.
4. After a written pack, its audio and images are fetched (Task 6 adds the call).

Moments that call it (all without `force`, except pull-to-refresh): cold start after `loadPacks`; a lesson's end, after its sync; `sendSavedLessons` when the API took lessons; the due timer (`_refreshDueCounts`, `cardModes: ['learned']`, with `force: true` for that one mode since cards just fell due); a language change after `loadPacks`; a filter change (`refresh`); `ConnectivityProvider` going from offline to online (listener added in `learn_screen_listeners.dart`).

- [ ] **Step 1: Write the failing tests**

```dart
test('nothing is fetched while a lesson waits in the outbox', () async {
  LessonService.send = (_) async => throw const NetworkException('offline');
  await LessonOutboxStore.put(pendingLesson(userId: 7));
  LearnService.post = (path, body) => fail('no fetch before the outbox is empty');
  await controller.topUpPacks(force: true);
});

test('the outbox is sent first, then the packs are fetched', () async {
  final order = <String>[];
  LessonService.send = (_) async => order.add('send');
  await LessonOutboxStore.put(pendingLesson(userId: 7));
  LearnService.post = (path, body) async { order.add(path); return answerFor(path, body); };
  await controller.topUpPacks(cardModes: const ['new'], force: true);
  expect(order.first, 'send');
  expect(order[1], '/lessons/generate');
});

test('a pack that is fresh and has a lesson is left alone', () async {
  controller.debugSeedPackForTest(packOf('new', lessons: 2, scope: controller.debugScope, fetchedAt: DateTime.now()));
  LearnService.post = (path, body) => fail('no fetch');
  await controller.topUpPacks(cardModes: const ['new']);
});

test('a failed fetch keeps the old pack', () async {
  controller.debugSeedPackForTest(packOf('new', lessons: 1, scope: 'other'));
  LearnService.post = (path, body) async => throw const NetworkException('offline');
  await controller.topUpPacks(cardModes: const ['new']);
  expect(await readPack('new'), isNotNull);
});

test('two moments at once fetch once', () async {
  var generates = 0;
  LearnService.post = (path, body) async { if (path == '/lessons/generate') generates++; return answerFor(path, body); };
  await Future.wait([controller.topUpPacks(cardModes: const ['new'], force: true), controller.topUpPacks(cardModes: const ['new'], force: true)]);
  expect(generates, 1);
});
```

- [ ] **Step 2: Run; expect FAIL**
- [ ] **Step 3: Implement the guard and wire the moments; delete the policy and its test**
- [ ] **Step 4: Run** `flutter test test/features/learn` — expected PASS
- [ ] **Step 5: Commit** ("Packs are topped up when connected and nothing waits to be sent")

---

### Task 6: Audio and images of a pack on the device

**Files:**
- Create: `app/lib/src/features/dictionary/data/lemma_clip_store.dart`
- Modify: `app/lib/src/features/dictionary/data/lemma_audio_service.dart`, `app/lib/src/core/images/concept_image_cache.dart`, `app/lib/src/features/learn/presentation/controllers/learn_controller_audio_helper.dart`, `learn_controller_packs.dart`
- Test: `app/test/features/dictionary/lemma_clip_store_test.dart`, extend the existing `LemmaAudioService` and `ConceptImageCache` tests

**Interfaces:**
- Produces:

```dart
class LemmaClipStore {
  /// Files `<application support>/lemma_clips/<lemmaId>.mp3`; at most 1,000, the least recently written go first.
  static Future<Uint8List?> read(int lemmaId);
  static Future<void> write(int lemmaId, Uint8List bytes);
  static Future<void> remove(int lemmaId);
  @visibleForTesting static void debugUseDirectory(Directory? root);
}

// LearnControllerAudioHelper
/// Fetches the clip of every learning lemma of [pack], one after another; never throws.
static Future<void> keepPackAudio(LessonPack pack);

// ConceptImageCache
/// Downloads [url] into the disk cache if it is not there; never throws.
static Future<void> keep(String url);
```

Decisions:
- `LemmaAudioService._bytesForLemma` looks in memory, then in `LemmaClipStore`, then fetches; what it fetches is written to the store. A forced regeneration (`force: true`) removes the stored clip first.
- `playLemma` with a CDN URL plays the stored bytes when there are any, and the URL otherwise (as now).
- `keepPackAudio` uses `LemmaAudioService.prefetchLemma` with the same lemma fields `prefetchLessonAudioFrom` passes, without its cap of 6.
- `ConceptImageCache`: `maxNrOfCacheObjects: 1000`, `stalePeriod: 30 days`, in a store named `concept_image_cache_v4`. `keep` is called for the image URL of each concept of a written pack, built the way `concept_card_image.dart` builds it.
- Both run after a pack is written (Task 5, step 4 of `topUpPacks`), not awaited by the hub.

- [ ] **Step 1: Write the failing tests**

```dart
test('a clip written is read back, and the 1,001st pushes the oldest out', () async {
  for (var id = 1; id <= 1001; id++) { await LemmaClipStore.write(id, Uint8List.fromList([id % 256])); }
  expect(await LemmaClipStore.read(1), isNull);
  expect(await LemmaClipStore.read(1001), isNotNull);
});

test('a clip on the device is played without a request', () async {
  await LemmaClipStore.write(42, Uint8List.fromList([1, 2, 3]));
  failOnAnyRequest();
  final played = await playAndCapture(lemmaId: 42, audioPath: 'https://media.talivo.org/a/42.mp3');
  expect(played, isA<BytesSource>());
});

test('what is fetched for a pack is on the device afterwards', () async {
  answerClipRequestsWith(Uint8List.fromList([9]));
  await LearnControllerAudioHelper.keepPackAudio(packOf('new', lessons: 1, cardsEach: 4));
  expect(await LemmaClipStore.read(lemmaIdOfFirstCard), isNotNull);
});

test('regenerating a clip drops the stored one', () async { /* write, playLemma(forceRegenerate: true), read returns the new bytes */ });
```

- [ ] **Step 2: Run; expect FAIL**
- [ ] **Step 3: Implement**
- [ ] **Step 4: Run** `flutter test test/features/dictionary test/features/learn test/core` — expected PASS
- [ ] **Step 5: Commit** ("A pack's audio and images are kept on the device")

---

### Task 7: The hub without a connection

**Files:**
- Modify: `app/lib/src/features/learn/presentation/screens/learn_screen_state.dart` and the part that holds `_loadLeitnerDistribution`; `app/lib/src/features/learn/presentation/widgets/lesson_start_widget_actions.dart`, `learn_hub_session_cards.dart`; `app/lib/src/features/learn/presentation/screens/learn_screen_filter_sheet.dart`
- Modify: `app/lib/src/l10n/app_*.arb` (9 files) and the generated files (`flutter gen-l10n`)
- Test: `app/test/features/learn/learn_hub_offline_test.dart`

**Interfaces:**
- Consumes: `ConnectivityProvider.isOnline`, `ApiResponseCache`, `canStartLessonFromCurrentWorkout`.

Decisions:
- **The bins chart and the counts show what was last loaded.** A loaded Leitner distribution is kept under the cache name `leitner_<kind.name>_<native>_<learning>`; when the load throws, the kept one is shown instead of the error state.
- **The "Offline" note**: one short line under the hub's header while `ConnectivityProvider.isOnline` is false. Plain text in the hub's muted style; no banner, no button.
- **A lesson card with nothing to start while offline** shows `needsConnection` as its subtitle instead of its counts, and is disabled. It is enabled whenever its pack has a lesson, whatever the counts say.
- **The filter sheet offline**: its Apply button is disabled and shows `needsConnection`.
- Strings, both new:

| Key | en | nl | fr | de | es | it | pt | pt_PT | lt |
|---|---|---|---|---|---|---|---|---|---|
| `offlineNote` | Offline | Offline | Hors ligne | Offline | Sin conexión | Offline | Sem conexão | Sem ligação | Neprisijungta |
| `needsConnection` | Needs a connection | Verbinding nodig | Connexion requise | Verbindung erforderlich | Requiere conexión | Serve una connessione | Requer conexão | Requer ligação | Reikia ryšio |

- [ ] **Step 1: Write the failing widget tests**

```dart
testWidgets('offline with packs: Review starts, the note shows', (tester) async {
  await pumpHub(tester, online: false, packs: [packOf('learned', lessons: 2, cardsEach: 10)], requestsFail: true);
  expect(find.text('Offline'), findsOneWidget);
  await tester.tap(find.byKey(reviewCardKey));
  await tester.pumpAndSettle();
  expect(lessonOnScreen(tester), isTrue);
});

testWidgets('offline without a New pack: the card says it needs a connection', (tester) async {
  await pumpHub(tester, online: false, packs: const [], requestsFail: true);
  expect(find.descendant(of: find.byKey(newCardKey), matching: find.text('Needs a connection')), findsOneWidget);
});

testWidgets('the bins show what was last loaded when the load fails', (tester) async {
  await seedLeitner(distributionWith(due: 12));
  await pumpHub(tester, online: false, packs: const [], requestsFail: true);
  expect(find.byType(LeitnerDistributionCard), findsOneWidget);
  expect(find.text('12'), findsWidgets);
});

testWidgets('online: no note', (tester) async {
  await pumpHub(tester, online: true, packs: const []);
  expect(find.text('Offline'), findsNothing);
});

testWidgets('a whole lesson offline: answers wait, then are sent once', (tester) async {
  var sent = 0;
  LessonService.send = (_) async => throw const NetworkException('offline');
  await pumpHub(tester, online: false, packs: [packOf('learned', lessons: 1, cardsEach: 2)], requestsFail: true);
  await doWholeLesson(tester);
  expect((await LessonOutboxStore.pending()).length, 1);
  LessonService.send = (_) async => sent++;
  await goOnline(tester);
  expect(sent, 1);
  expect(await LessonOutboxStore.pending(), isEmpty);
});
```

- [ ] **Step 2: Run; expect FAIL**
- [ ] **Step 3: Implement; add the two strings to all nine ARB files and run `flutter gen-l10n`**
- [ ] **Step 4: Run** `flutter test test/features/learn test/l10n` — expected PASS; the existing hub tests (`learn_hub_fits_screen_test.dart`, `learn_hub_layout_test.dart`) still pass with the note absent online.
- [ ] **Step 5: Commit** ("The Learn hub works without a connection")

---

### Task 8: The whole thing, on a phone

- [ ] **Step 1: All tests and checks**

Run from the repo root: `make app-test` then `make prepush`
Expected: all pass; no file over its line budget (`hotspot_allowlist.json`: `learn_screen.dart`'s library must not grow past its entry; lower the entry if it shrank).

- [ ] **Step 2: On the iOS Simulator, against staging**

1. Sign in, open Learn for Words, wait for the hub to settle, then turn the Mac's network off.
2. Do a Review lesson to its report; start a second one; do a New lesson; start Practice three times. Each starts at once, with sound.
3. Close the app and open it again, still offline: the hub shows the bins, the note "Offline", and the lessons still to do. The lessons done are not offered again.
4. Switch to Phrases: the same.
5. Network on: within a few seconds the note goes, and `lesson` rows for the lessons done offline exist once each (`learnfromdata/scripts/prod-sql` is for production only; check staging through the admin or the API's `/lessons` listing).
6. Pull to refresh: three fresh packs.

- [ ] **Step 3: Push**

```bash
git push origin development
```

Report what was and was not checked in step 2.
