# Offline Cards and Language Switch Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Cards tabs work read-only without a connection, with text search, and the learner can switch to a language studied before while offline.

**Architecture:** The whole Cards list of a subject and language pair is kept as one file and shown when the list request cannot reach the server; search runs on the device over it. A language switch that cannot reach the server is applied on the device and remembered in one small store; that waiting change is the single flag that holds back New and Review and lesson fetches until it is sent.

**Tech Stack:** Flutter (`app/`, package `archipelago`), `ApiResponseCache` (files per user), `DictionaryController` / `DictionaryService`, `AuthProvider`, `ConnectivityProvider`, `OfflineNote`, `KeptBoardCoordinator`.

**Spec:** `docs/superpowers/specs/2027-01-01-offline-design.md` (sections "Cards: the whole list, read-only", "Switching language offline", "Languages"). Plans 1 and 2: `docs/superpowers/plans/2027-01-01-offline-word-lessons.md`, `docs/superpowers/plans/2027-01-01-offline-rules-symbols.md`.

## Global Constraints

- One rule: try the network; when it cannot be reached (`NetworkException`), use what is on the device, of any age. There is no offline mode in the code. `ConnectivityProvider` only drives notes, disabled controls and the moment to sync.
- Cards are read-only offline, in all subjects: the controls that change data or ask the AI (edit, delete, create, move, report, image actions, learn this card, deck actions) are not shown offline. A control that cannot be hidden without breaking the layout is disabled. Nothing offline starts a request that changes data.
- Online with a working connection, the Cards tab makes the same requests as now and shows the same things, plus the background fetch of the whole list (pages of 100, at most once a day per subject and pair).
- A lesson answered is never lost or counted twice. The outbox and drafts are not changed.
- While a language change waits to be sent: New and Review start in no subject; Practice and Cards work; nothing about lessons is fetched.
- The language change made last wins: a change waiting on the device is sent before the account is read from the server again.
- Files are per user, subject and language pair. A language switch deletes nothing. Another user on the device never sees the first one's files or waiting change.
- No new strings: `offlineNote`, `needsConnection`, `offlineReconnectToContinue` exist in all 9 locales.
- The API (`api/`) is not changed. `POST /dictionary` takes at most 100 cards a page.
- `AGENTS.md`: `presentation -> domain <- data`; `*_store.dart` and `*_service.dart` in `features/<f>/data/`; files of at most 800 lines (`app_home_state.dart` 753, `dictionary_screen_state.dart` 685, `dictionary_controller.dart` 631: add little there, use the existing `part` files); no new suffixes.
- `app/pubspec.lock` is never committed. Commit by explicit paths. Push `development` only.

## Decisions that differ from the spec

- **The kept whole list is never patched** (as the spec says). Any card change, anywhere in the app, marks the user's kept lists as due; a due list is fetched again in the background two minutes after the last change, or at the next list load. (The first version of this plan patched the list; the Task 1 review measured the cost of decoding megabytes on the UI thread at every edit and found change paths the patching missed.)
- **Offline, the tab shows the kept whole list whenever the list request cannot reach the server**, also where the first-page cache could have answered: one path offline.
- **New and Review wait after an offline language switch** (owner's decision): the spec said they work with older lessons.

## Review Focus

1. The learner edits or deletes a card online, then goes offline: the kept list shows the change; a card moved from Words to Phrases is in the Phrases list only.
2. Offline cold start with the default random sort and a saved filter: the whole kept list shows, search finds a card by its word in either language, and no control starts a request.
3. A whole-list fetch cut short (connection lost at page 7, user or pair changed meanwhile): the file kept before stays as it was.
4. A language switched offline, the app closed and opened offline: the new pair is still the one in use, New and Review are still held back, Practice starts.
5. Back online with a waiting change: it is sent before the account is refreshed, so the server's older pair never replaces it; when the server refuses the change (4xx), the device goes back to the server's pair and says so.

Each has a test in the task that owns the code (Tasks 1, 2, 1, 4 and 4).

## File map

| File | Role |
|---|---|
| `lib/src/features/dictionary/data/cards_list_store.dart` | new: the kept whole list (read, write, age) |
| `lib/src/features/dictionary/data/dictionary_service.dart` | modified: `wholeList` |
| `lib/src/features/dictionary/domain/cards_search.dart` | new: search on the device |
| `lib/src/features/shared/data/api_response_cache.dart` | modified only if the patch methods mix subjects or pairs |
| `lib/src/features/dictionary/presentation/controllers/dictionary_controller*.dart` | modified: keep the list, show it offline |
| `lib/src/features/dictionary/presentation/screens/dictionary_screen_*.dart`, `helpers/dictionary_screen_action_helper.dart`, `widgets/…` | modified: note, disabled actions |
| `lib/src/features/course/presentation/screens/theory_cards_screen.dart`, `lib/src/features/symbols/presentation/screens/symbol_cards_screen.dart` | modified: note, no-board note, reload on reconnect |
| `lib/src/features/shared/data/language_change_store.dart` | new: the waiting language change |
| `lib/src/features/shared/providers/auth_provider*.dart`, `lib/src/features/shared/domain/user.dart` | modified: switch on the device, send later |
| `lib/src/features/shared/providers/languages_provider.dart` | modified: the list of languages is kept |
| `lib/src/features/learn/data/lesson_service.dart` | modified: `mayFetch` is false while a change waits |
| `learn_hub_session_cards.dart`, `course_screen.dart`, `symbols_screen.dart` | modified: New and Review held back |

Paths are under `app/`. Tests mirror them under `app/test/`.

---

### Task 1: The whole Cards list is kept

**Files:**
- Create: `lib/src/features/dictionary/data/cards_list_store.dart`, `lib/src/features/dictionary/domain/cards_search.dart`
- Modify: `lib/src/features/dictionary/data/dictionary_service.dart`, `lib/src/features/dictionary/presentation/controllers/dictionary_controller.dart`, `dictionary_controller_loading.dart`, `lib/src/features/shared/data/api_response_cache.dart` (only if step 5 finds a fault)
- Test: `test/features/dictionary/cards_list_store_test.dart`, `cards_search_test.dart`, `dictionary_whole_list_test.dart`, `test/features/shared/data/api_response_cache_test.dart`

**Interfaces:**
- Consumes: `ApiResponseCache.instance` (`get`, `set`, `getParsed`, `patch`, `upsertDictionaryConcept`, `removeConceptFromDictionary`); `DictionaryService.instance.getDictionary(...)` (`POST /dictionary`, `sortBy: 'pack'`, `pageSize: 100`); `PairedDictionaryItem.fromJson`; `CardKind.storageSuffix`.
- Produces:
  - `class CardsListStore` with `static String nameOf(CardKind kind, String native, String learning)` → `'dictionary_all${kind.storageSuffix}_${native}_$learning'` (lower-case codes; the `dictionary_` prefix is what makes the existing patch methods reach it), `static Future<List<Map<String, dynamic>>?> read({required int userId, required CardKind kind, required String native, required String learning})` (the raw item JSON; null when absent or unreadable), `static Future<void> write({required int userId, required CardKind kind, required String native, required String learning, required List<Map<String, dynamic>> items, DateTime? now})`, `static Future<DateTime?> fetchedAt({...same four...})`.
  - Kept JSON: `{"kind": "<kind.name>", "lang_native": "...", "lang_learning": "...", "fetched_at": "<ISO>", "total": n, "items": [ ...as the API sent them... ]}`.
  - `Future<List<Map<String, dynamic>>> DictionaryService.wholeList({required int userId, required CardKind kind, required List<String> visibleLanguageCodes, bool Function()? stillWanted})`: pages of 100 in `pack` order, no search, no filters beyond subject and pair, until `has_next` is false; throws when a page fails; returns early with a `StateError` when `stillWanted` says no.
  - `List<PairedDictionaryItem> searchCards(List<PairedDictionaryItem> items, String query)` in `cards_search.dart`: case-insensitive, ignores leading and trailing spaces, matches when every word of the query is in the text of any of the card's lemmas (`translation`) in either language; an empty query returns `items`.
  - `Future<void> DictionaryController.keepWholeList()`: runs after a list load from the API succeeded; does nothing when one runs already, when there is no user or pair, or when the kept file is less than 24 hours old; writes only when every page came and user, subject and pair are still the same.

- [ ] **Step 1: Write the failing store tests**

```dart
test('a list written is read back, per user, subject and pair', () async {
  await CardsListStore.write(userId: 1, kind: CardKind.words, native: 'en', learning: 'fr', items: [_item(7)]);
  expect((await CardsListStore.read(userId: 1, kind: CardKind.words, native: 'en', learning: 'fr'))!.single['concept_id'], 7);
  expect(await CardsListStore.read(userId: 2, kind: CardKind.words, native: 'en', learning: 'fr'), isNull);
  expect(await CardsListStore.read(userId: 1, kind: CardKind.sentences, native: 'en', learning: 'fr'), isNull);
  expect(await CardsListStore.read(userId: 1, kind: CardKind.words, native: 'en', learning: 'es'), isNull);
});
test('a file that cannot be read counts as none', () async { /* set a string that is not the shape */ });
test('fetchedAt is the time of the write', () async { /* write(now: t) → fetchedAt == t */ });
```

- [ ] **Step 2: Run them** — `cd app && flutter test test/features/dictionary/cards_list_store_test.dart`. Expected: FAIL, `CardsListStore` is not defined.

- [ ] **Step 3: Implement `CardsListStore`** over `ApiResponseCache` (as `TheoryCardStore` and `LessonPackStore` do). Run the tests: PASS.

- [ ] **Step 4: Search, test first**

```dart
test('search finds a card by a word in either language, whatever the case', () {
  final items = [_card(1, native: 'the dog', learning: 'le chien'), _card(2, native: 'cat', learning: 'le chat')];
  expect(searchCards(items, 'CHIEN').map((i) => i.conceptId), [1]);
  expect(searchCards(items, ' cat ').map((i) => i.conceptId), [2]);
  expect(searchCards(items, 'le ch').map((i) => i.conceptId), [1, 2]);
  expect(searchCards(items, ''), items);
  expect(searchCards(items, 'zebra'), isEmpty);
});
```

Run (FAIL, not defined), implement `searchCards`, run (PASS).

- [ ] **Step 5: The patch methods, checked against the kept list**

Add to `api_response_cache_test.dart`, with a first-page entry and a whole-list entry for Words and for Phrases of pair en/fr and a whole-list entry for Words of en/es:

```dart
test('an updated card replaces itself only in the lists of its subject and pair', ...);
test('a new card goes into the lists of its subject and pair only', ...);
test('a card moved to Phrases leaves the Words lists and is in the Phrases lists', ...);
test('a deleted card leaves every list', ...);
```

Read `upsertDictionaryConcept` and `removeConceptFromDictionary` first. Where a test fails, fix the method so an entry is patched only when the entry's own `kind` and pair (read from the kept JSON: `lang_native`, `lang_learning`, and for the whole list `kind`; the first-page entry's subject is in its name) match the card's. Do not change what they do for the first-page entries beyond that.

- [ ] **Step 6: `wholeList` and `keepWholeList`, test first**

In `dictionary_whole_list_test.dart`, with the harness of `test/support/cards_screen_harness.dart` or a fake transport counting `POST /dictionary` requests with `page_size` 100:

```dart
test('the whole list is fetched in pages of 100 and kept', ...);          // 230 cards → 3 requests, 230 items kept in pack order
test('a list kept less than a day ago is not fetched again', ...);        // 0 requests
test('a list kept more than a day ago is fetched again', ...);
test('a page that fails keeps the file as it was', ...);                   // Review Focus 3
test('a pair change during the fetch writes nothing', ...);                // Review Focus 3
test('a second call while one runs makes no request', ...);
```

Implement `DictionaryService.wholeList` and `DictionaryController.keepWholeList`; call `keepWholeList()` un-awaited where a list load from the API has succeeded (`_loadUserAndDictionary` and `loadForLanguageSwitch`; not after a search or a load-more). Errors are swallowed.

- [ ] **Step 7: Run** `flutter test test/features/dictionary test/features/shared` and `flutter analyze`. Expected: all pass, no issues.

- [ ] **Step 8: Commit**

```bash
git add -- app/lib/src/features/dictionary app/lib/src/features/shared/data/api_response_cache.dart app/test/features/dictionary app/test/features/shared/data/api_response_cache_test.dart
git commit -m "The whole Cards list is kept on the device" -- app/lib/src/features/dictionary app/lib/src/features/shared/data/api_response_cache.dart app/test/features/dictionary app/test/features/shared/data/api_response_cache_test.dart
```

---

### Task 2: The Cards tab offline

**Files:**
- Modify: `lib/src/features/dictionary/presentation/controllers/dictionary_controller.dart`, `dictionary_controller_loading.dart`, `lib/src/features/dictionary/presentation/screens/dictionary_screen_state.dart`, `dictionary_screen_state_build.dart`, `dictionary_screen_body.dart`, `helpers/dictionary_screen_action_helper.dart`, `lib/src/features/dictionary/presentation/widgets/common/dictionary_item_state_actions.dart`, `widgets/concept_drawer/concept_image_widget.dart`, `widgets/sheets/visibility_options_sheet.dart`, the FAB widget (`DictionaryFabButtons`)
- Test: `test/features/dictionary/cards_offline_test.dart` (new; do not grow `cards_screen_test.dart`)

**Interfaces:**
- Consumes: Task 1 (`CardsListStore.read`, `searchCards`); `OfflineNote` (`lib/src/common_widgets/offline_note.dart`); `ConnectivityProvider.isOnline`; `HydratingFilterSheetModal`'s `applyNeedsConnection`; `FakeConnectivity` (`test/support/fake_connectivity.dart`).
- Produces: `bool get DictionaryController.showsKeptList` (true while the list on screen is the kept whole list); `Future<void> DictionaryController.reloadAfterReconnect()`.

- [ ] **Step 1: Write the failing tests** (every request fails with `NetworkException`; a whole list of 130 Words cards is kept; the saved sort is `random`, a topic filter is saved)

```dart
testWidgets('offline cold start shows the whole kept list and the Offline note', ...);   // 130 in the count, OfflineNote found, no error view
testWidgets('search offline finds a card on the device and makes no request', ...);      // Review Focus 2
testWidgets('offline, the filter sheet opens at once; Apply and the sort are off', ...); // needsConnection shown
testWidgets('offline, edit, delete, create, learn this card, report and the image actions are not shown', ...); // none found on the list or on an opened card; 0 requests
testWidgets('a card opened while online whose edit is tapped after the connection dropped starts nothing', ...);
testWidgets('offline with nothing kept, the error view says there is no connection', ...); // as today
testWidgets('when the connection comes back the list loads from the API', ...);           // one POST /dictionary page 1, showsKeptList false
testWidgets('online, a list request that cannot reach the server shows the kept list', ...);
test('online with a working connection the tab makes the same requests as before', ...);  // compare with the counts in cards_screen_test
```

- [ ] **Step 2: Run them** — `flutter test test/features/dictionary/cards_offline_test.dart`. Expected: FAIL (error view instead of the list).

- [ ] **Step 3: The controller shows the kept list**

In `_loadUserAndDictionary`, `loadForLanguageSwitch` and `_performSearch`: when the request throws `NetworkException`, read `CardsListStore` for the user, subject and pair; when it has a list, show all of it (`hasNext` false, total = its length, no paging), set `showsKeptList`, and set no error. Parse the items off the main thread (`compute`) when there are more than 200. While `showsKeptList`: `setSearchQuery` filters with `searchCards` after the same 300 ms debounce and makes no request; `loadMoreDictionary`, `setSortOption` and filter changes do nothing; `refreshConceptItem` is not called. `reloadAfterReconnect()` runs the normal first load (`reset: true`) and clears `showsKeptList` when it succeeds.

- [ ] **Step 4: The screen**

- `OfflineNote` at the top of the list (where the title count sits), shown by the widget itself when offline.
- On the offline-to-online edge while the tab is in view: `reloadAfterReconnect()` once (track the edge as `KeptBoardCoordinator` does; no second listener if `DictionaryScreenState` already watches connectivity).
- `showFilteringMenu`: offline, do not await `refreshTotalConceptsWithoutTopic()`; pass `applyNeedsConnection: true`; the sort options and deck actions are disabled. The search field works.
- Offline these are not shown: the create button (+), and on a card edit, delete, learn this card, report and the image actions (`_reloadFromLibrary`, `_generateFromCaption`); the community decks section. One place decides it (a `readOnly` value passed down from the screen, true when offline), not a connectivity check per widget. As a second line, the handlers behind them (`handleEdit`, `handleDelete`, `_openCreate`, the learn-this-card action) return at once when offline, so a control that was on screen at the moment the connection dropped starts nothing. Pull-to-refresh offline does nothing.

- [ ] **Step 5: Run** `flutter test test/features/dictionary test/features/create` and `flutter analyze`. Expected: all pass.

- [ ] **Step 6: Commit** (`git add -- <paths> && git commit -m "The Cards tab shows the kept list and is read-only without a connection" -- <paths>`)

---

### Task 3: The Rules and Symbols cards screens say they are offline

**Files:**
- Modify: `lib/src/features/course/presentation/screens/theory_cards_screen.dart`, `lib/src/features/symbols/presentation/screens/symbol_cards_screen.dart`
- Test: `test/features/course/theory_cards_offline_test.dart`, `test/features/symbols/symbol_cards_offline_test.dart` (new)

**Interfaces:**
- Consumes: `KeptBoardCoordinator` (`keptBoard`, `hubInView`, `noBoardNote(context, key:, loadFailed:)`, its refresh on reconnect); `OfflineNote`.

- [ ] **Step 1: Write the failing tests** (both screens, all requests failing)

```dart
testWidgets('offline with a kept board: the cards show under the Offline note', ...);
testWidgets('offline with nothing kept: "needs a connection", no Retry', ...);
testWidgets('when the connection comes back the board loads once', ...);
testWidgets('online, a failed load still shows Retry', ...);
```

- [ ] **Step 2: Run them.** Expected: FAIL (no `OfflineNote`, Retry shown offline).

- [ ] **Step 3: Implement.** Both states mix in `KeptBoardCoordinator` (`hubInView` is the screen's `isCurrentTab`; the lesson methods stay unused), replace their own "load failed" blocks with `noBoardNote`, and put `OfflineNote` above the list. Pull-to-refresh stays.

- [ ] **Step 4: Run** `flutter test test/features/course test/features/symbols`. Expected: PASS.

- [ ] **Step 5: Commit** (`"The Rules and Symbols cards screens say when they are offline"`)

---

### Task 4: A language switch without a connection

**Files:**
- Create: `lib/src/features/shared/data/language_change_store.dart`
- Modify: `lib/src/features/shared/domain/user.dart`, `lib/src/features/shared/providers/auth_provider.dart`, `auth_provider_profile.dart`, `auth_provider_session.dart`, `lib/src/features/shared/providers/languages_provider.dart`, `lib/src/features/learn/data/lesson_service.dart`, `lib/src/app_home_state.dart` (or its bootstrap coordinator: the reconnect moment)
- Test: `test/features/shared/language_change_store_test.dart`, `test/features/shared/auth_language_switch_offline_test.dart`, `test/features/shared/languages_provider_test.dart`, `test/features/learn/lesson_service_may_fetch_test.dart`

**Interfaces:**
- Consumes: `AuthProfileApi.updateUserLanguages` (`PATCH /auth/update-languages`); `AuthProvider._saveUser`, `_refreshUserFromApi`, `_mutateAuthState`; `NetworkException`; `ApiResponseCache`; `LessonService.mayFetch`.
- Produces:
  - `class LanguageChangeStore` (SharedPreferences, key `language_change_v1_<userId>`, JSON `{"native": "..", "learning": "..", "server_native": "..", "server_learning": ".."}`): `static Future<({String native, String? learning, String serverNative, String? serverLearning})?> read(int userId)`, `static Future<void> write(int userId, {...})`, `static Future<void> clear(int userId)`, `static Future<bool> waiting(int userId)`.
  - `User User.withLanguages({required String langNative, required String? langLearning})` (through `toJson`/`fromJson`).
  - `bool get AuthProvider.languageChangeWaiting` (kept in memory, loaded with the saved user).
  - `Future<void> AuthProvider.sendLanguageChange()`: does nothing when none waits or one is being sent; sends the waiting pair; on success takes the server's user, clears the store and notifies; on `NetworkException` or a server error (5xx) leaves it; when the server refuses the change (4xx) clears the store, goes back to the server's pair (`server_native`, `server_learning`), notifies, and returns the message for a snackbar.
  - `AuthProvider.updateUserLanguages` (same signature and result map): when the request throws `NetworkException`, sets the pair on `_currentUser` with `withLanguages`, saves the user, writes the store (keeping the first `server_*` pair when a change already waits; clearing the store when the new pair equals it), notifies, and returns `{'success': true, 'user': user, 'offline': true}`. Any other failure is as now.
  - `LanguagesProvider`: a successful `refresh` keeps the raw list under `ApiResponseCache` name `languages` (user id null); when a load fails and nothing is in memory, the kept list is used and `isInitialized` is true.
  - `LessonService.mayFetch(userId)` answers false while `LanguageChangeStore.waiting(userId)`, after sending what waits in the outbox as now.

- [ ] **Step 1: Write the failing tests**

```dart
// language_change_store_test.dart
test('a change written is read back for its user only, and gone after clear', ...);

// auth_language_switch_offline_test.dart  (fake transport; PATCH throws NetworkException unless told otherwise)
test('offline, the switch takes effect on the device and waits', ...);            // currentUser.langLearning == 'es', languageChangeWaiting, saved session has 'es', listeners notified once
test('a saved session with a waiting change is loaded as it was left', ...);      // Review Focus 4: new AuthProvider → 'es', waiting
test('switching back offline to the server\'s pair drops the waiting change', ...);
test('a second offline switch keeps the first server pair', ...);
test('sendLanguageChange sends the waiting pair, takes the server\'s user and stops waiting', ...);
test('a waiting change is sent before the account is refreshed; the server\'s older pair never replaces it', ...); // Review Focus 5: request order PATCH then GET; with PATCH still failing on network the pair stays 'es'
test('a change the server refuses puts the server\'s pair back and stops waiting', ...); // Review Focus 5
test('signing out clears the waiting change', ...);
test('online, a switch behaves as before', ...);                                   // one PATCH, no store entry

// languages_provider_test.dart
test('the list of languages is kept and used when the request fails at start', ...);

// lesson_service_may_fetch_test.dart
test('nothing may be fetched while a language change waits', ...);
```

- [ ] **Step 2: Run them.** Expected: FAIL (`LanguageChangeStore` not defined; the offline switch returns `success: false`).

- [ ] **Step 3: Implement** the store, `User.withLanguages`, the three `AuthProvider` changes and `LanguagesProvider`. In `_refreshUserFromApi`: `await sendLanguageChange()` first; when a change still waits afterwards, take everything from the server's user except the pair. `sendLanguageChange()` is also called on the offline-to-online edge (where `app_home` already has `ConnectivityProvider`; one listener, removed on dispose). Sign-out clears the store with the user's other data.

- [ ] **Step 4: Callers of the switch.** `applyLearningLanguage` (`lib/src/common_widgets/learning_language_picker.dart`), `AccountSettingsSheet._saveLanguage` and the onboarding screen treat `success: true` as now; nothing else changes there. The picker opens offline because the languages are kept.

- [ ] **Step 5: Run** `flutter test test/features/shared test/features/learn test/common_widgets` and `flutter analyze`. Expected: all pass.

- [ ] **Step 6: Commit** (`"A language switch without a connection takes effect on the device and is sent later"`)

---

### Task 5: New and Review wait after an offline switch

**Files:**
- Modify: `lib/src/features/learn/presentation/widgets/learn_hub_session_cards.dart` (and the place a Words lesson start is decided), `lib/src/features/course/presentation/screens/course_screen.dart`, `lib/src/features/symbols/presentation/screens/symbols_screen.dart`, `lib/src/features/shared/presentation/coordinators/kept_board_coordinator.dart`
- Test: `test/features/learn/learn_language_change_waiting_test.dart`, `test/features/course/course_language_change_waiting_test.dart`, `test/features/symbols/symbols_language_change_waiting_test.dart` (new)

**Interfaces:**
- Consumes: `AuthProvider.languageChangeWaiting`, `sendLanguageChange()` (Task 4); the existing `needsConnection` presentation of a start card in each hub.
- Produces: `bool get KeptBoardCoordinator.newAndReviewWait` (reads `AuthProvider.languageChangeWaiting`), used by both board hubs.

- [ ] **Step 1: Write the failing tests** (in each of the three hubs; a language change waits, packs or board and cards of the pair are kept, requests fail)

```dart
testWidgets('while a language change waits, New and Review say "needs a connection" and do not start', ...);
testWidgets('Practice starts from what is kept', ...);
testWidgets('once the change is sent, New and Review are back and the hub loads from the API', ...);
testWidgets('with no change waiting, offline New and Review start from what is kept, as before', ...);
```

- [ ] **Step 2: Run them.** Expected: FAIL (New and Review start).

- [ ] **Step 3: Implement.** In each hub the New and Review cards take the disabled "needs a connection" state while the change waits, and their start paths return early. The hubs already listen to `AuthProvider`; when `languageChangeWaiting` turns false they refresh once (Words: `topUpPacks()`; Rules and Symbols: `refresh()`).

- [ ] **Step 4: Run** `flutter test test/features/learn test/features/course test/features/symbols`. Expected: PASS.

- [ ] **Step 5: Commit** (`"New and Review wait for a connection after a language switch made offline"`)

---

### Task 6: Whole-branch checks and the device run

- [ ] **Step 1:** `make app-test`. Expected: "All tests passed!".
- [ ] **Step 2:** `make prepush`. Expected: "file sizes and lint as CI runs them: OK".
- [ ] **Step 3 (owner, on a simulator or phone against staging):** online, open Cards for Words and Phrases and wait a minute; airplane mode; restart the app. Cards shows the whole list with the Offline note; search finds a card; edit, delete and + say they need a connection. Switch to a language studied before: Cards and Practice work, New and Review say they need a connection. Airplane mode off: the note goes, New and Review come back, and the account on staging has the new language.
- [ ] **Step 4:** push `HEAD:development`.
