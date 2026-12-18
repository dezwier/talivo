# Glass tab bar on iPhone Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On iPhone the home bar (flag, Cards, Learn, Profile) is Apple's native iOS 26 Liquid Glass tab bar, with content scrolling under it.

**Architecture:** A new widget `AppHomeGlassTabBar` wraps `CNTabBar` from `cupertino_native_better` (a Flutter widget over a native `UITabBar`). `AppHomeBottomNav` uses it on iOS and keeps `BottomNavigationBar` on Android; the tour and picker anchors stay invisible Flutter boxes laid over the bar. The home `Scaffold` extends its body under the bar on iOS.

**Tech Stack:** Flutter 3.38.5, `cupertino_native_better: ^2.24.2`, go_router 14, Xcode 26.2, iOS 26.2 simulator.

**Spec:** `docs/superpowers/specs/2026-12-18-glass-tab-bar-design.md`

## Global Constraints

- iOS only; Android keeps today's `BottomNavigationBar` unchanged.
- iOS deployment target stays 15.0; below iOS 26 the package draws its own `CupertinoTabBar` fallback.
- The flag item is never selected; tapping it opens the learning-language picker.
- Item order: flag, Cards, Learn, Profile. Tab index `t` sits at bar index `t + 1` (`AppHomeBottomNav.barIndexOfTab`).
- SF Symbols: Cards `rectangle.stack` / `rectangle.stack.fill`, Learn `graduationcap` / `graduationcap.fill`, Profile `person` / `person.fill`, a language without a flag asset `globe`.
- Selected tint: `Theme.of(context).colorScheme.onSurface`.
- Dart files ≤ 800 lines; no new `*_manager`, `*_handlers` or `*_helpers` names (AGENTS.md).
- Work lands on `development`; push `development` only.

## Review Focus

- A learning language with no flag asset (null, empty, or not in the asset set) shows the globe and still opens the picker. Test in Task 1.
- Changing the learning language swaps the flag in the bar without a restart. Test in Task 1.
- A sheet, dialog or the language picker over the bar: the bar steps aside and the modal's own content stays visible. Checked on the simulator in Task 3.
- Dark mode: the bar follows the app's brightness. Checked on the simulator in Task 3.
- The last row of every tab, and floating buttons, clear the bar; toasts float above it. Checked on the simulator in Task 2.

---

### Task 1: The glass bar widget (and the go/no-go on the flag)

**Files:**
- Modify: `app/pubspec.yaml` (add `cupertino_native_better: ^2.24.2`)
- Modify: `app/lib/src/common_widgets/language_flag_widget.dart` (make the asset lookup public)
- Create: `app/lib/src/app_home_glass_tab_bar.dart`
- Modify: `app/lib/src/app_home_bottom_nav.dart` (iOS branch uses it; remove the iOS-only params it no longer needs: `iosBottomInsetCap`, `iosNavTopWhitespace`, and the `CupertinoTabBar` code)
- Test: `app/test/app_home_bottom_nav_test.dart`

**Interfaces:**
- Produces, in `language_flag_widget.dart`: `String? languageFlagAsset(String? code)`: `'assets/languages/$code.png'` when the code has an asset, else null. `LanguageFlagWidget` uses it too.
- Produces, in `app_home_glass_tab_bar.dart`:
  ```dart
  class AppHomeGlassTabBar extends StatelessWidget {
    const AppHomeGlassTabBar({super.key, required int currentIndex, required ValueChanged<int> onTap,
      required String? languageCode, required String languageLabel, String? languageTooltip,
      required VoidCallback onLanguageTap, required AppLocalizations l10n});
  }
  ```
  `currentIndex` and `onTap` are tab indices (`AppHomeTabIndex`); it builds `CNTabBar(currentIndex: AppHomeBottomNav.barIndexOfTab(currentIndex), onTap: (i) => onTap(i - 1), tint: onSurface, items: [...])`. Item 0: `CNTabBarItem(imageAsset: CNImageAsset(path), label: languageLabel, semanticLabel: languageTooltip ?? l10n.settingsLanguageLabelLearning, onPressed: onLanguageTap)`, or `icon: CNSymbol('globe')` when `languageFlagAsset` is null.
- `AppHomeBottomNav`'s public API is otherwise unchanged; on iOS `navPulseTicks` is ignored.

- [ ] **Step 1: Write the failing tests** in `app_home_bottom_nav_test.dart`, each with `debugDefaultTargetPlatformOverride = TargetPlatform.iOS` (reset in `tearDown`):
  - `'on iOS the bar is the native glass bar: flag, Cards, Learn, Profile'`: `find.byType(CNTabBar)` finds one; `items.length == 4`; `items[0].imageAsset!.assetPath == 'assets/languages/it.png'`; `items[1].icon!.name == 'rectangle.stack'`, `items[1].activeIcon!.name == 'rectangle.stack.fill'` (likewise Learn, Profile); `currentIndex == 2` for tab Learn (1).
  - `'on iOS the flag opens the picker and is never a tab'`: `items[0].onPressed!()` calls `onLanguageTap` once; `CNTabBar.onTap(3)` calls the bar's `onTap` with `2`.
  - `'on iOS a language without a flag shows the globe'`: `languageCode: null` and `languageCode: 'zz'` give `items[0].imageAsset == null`, `items[0].icon!.name == 'globe'`, `onPressed != null`.
  - `'on iOS a new learning language swaps the flag'`: pump with `'it'`, then `'fr'`; `items[0].imageAsset!.assetPath == 'assets/languages/fr.png'`.
  - `'on iOS a key over each item, the flag anchor over the flag'`: all four `itemKeys` and `languageFlagAnchor` have a laid-out `RenderBox`; the flag anchor's rect equals `itemKeys[languageItem]`'s and is the leftmost.
  The existing tests (default platform, Android) stay as they are.
  If `CNTabBar` cannot be pumped in a widget test on iOS (platform view / method channel), mock its channel with `TestDefaultBinaryMessengerBinding` and note how in a comment.

- [ ] **Step 2: Run them and see them fail**
  Run: `cd app && flutter test test/app_home_bottom_nav_test.dart`
  Expected: the five new tests fail (`CNTabBar` not found); the existing ones pass.

- [ ] **Step 3: Add the dependency, `languageFlagAsset`, `AppHomeGlassTabBar`, and the iOS branch in `AppHomeBottomNav`.** On iOS, `AppHomeBottomNav.build` returns `AppSnackbarBottomObstruction(child: _withItemAnchors(AppHomeGlassTabBar(...)))`; `_withItemAnchors` wraps the flag's box in `KeyedSubtree(key: languageFlagAnchor, ...)` so the picker opens from it. Remove the old `languageFlagAnchor` placement in `_languageIcon` only for iOS (Android keeps it).

- [ ] **Step 4: Run the tests and see them pass**
  Run: `cd app && flutter test test/app_home_bottom_nav_test.dart && flutter analyze --no-fatal-infos`
  Expected: all pass, no analyzer errors.

- [ ] **Step 5: Go / no-go on the simulator.** Build and launch on the iOS 26.2 simulator against staging (`make run-app`, or `flutter run -d <sim>`), sign in, and check:
  - the flag shows in full colour (not a one-colour silhouette);
  - tapping the flag opens the picker, and the selected tab doesn't change;
  - sliding a finger along the bar shows the glass lens.
  If the flag is tinted or tapping it selects it: stop, commit nothing further, and report back to the user with what you saw.

- [ ] **Step 6: Commit**
  ```bash
  git add -- app/pubspec.yaml app/pubspec.lock app/ios/Podfile.lock app/lib/src/app_home_glass_tab_bar.dart app/lib/src/app_home_bottom_nav.dart app/lib/src/common_widgets/language_flag_widget.dart app/test/app_home_bottom_nav_test.dart
  git commit -m "iPhone: the home bar is Apple's glass tab bar (cupertino_native_better)" -- <same paths>
  ```

### Task 2: Content scrolls under the bar

**Files:**
- Modify: `app/lib/src/app_home_state.dart` (`Scaffold(extendBody: isIos)` in the small-screen branch)
- Modify: the tab screens whose scroll views or bottom-anchored buttons end up behind the bar (found in Step 2)
- Test: `app/test/app_home_push_route_test.dart` or a new `app/test/app_home_extend_body_test.dart`

**Interfaces:**
- Consumes: `AppHomeBottomNav` from Task 1.
- Rule for every tab screen: bottom padding of a scroll view, and the bottom offset of a floating button, add `MediaQuery.paddingOf(context).bottom` (which, with `extendBody`, is the bar's height).

- [ ] **Step 1: Write the failing test** `'on iOS the home extends its body under the bar'`: pump the home's small-screen `Scaffold` on iOS; `tester.widget<Scaffold>(...).extendBody == true`; on Android `false`.
- [ ] **Step 2: Run it and see it fail.** Run: `cd app && flutter test test/app_home_extend_body_test.dart`. Expected: FAIL.
- [ ] **Step 3: Set `extendBody`.** Run the test again: PASS.
- [ ] **Step 4: Audit on the simulator.** For each tab (Cards in both study modes, Learn, Profile), scroll to the end: the last row sits above the bar, floating buttons sit above it, and a toast (`AppSnackbarToast`) appears above it. Fix each screen that fails by the rule above. List the screens you changed in the commit message.
- [ ] **Step 5: Commit** the files by path, message `"iPhone: tabs scroll under the glass bar"`.

### Task 3: Modals over the bar, and the full check

**Files:**
- Modify: `app/lib/src/app_router.dart` (`GoRouter(observers: [CNTabBarRouteObserver()], ...)`)

- [ ] **Step 1: Register the observer.** Run `cd app && flutter test` — the whole suite passes.
- [ ] **Step 2: Check on the iOS 26.2 simulator**, light and dark mode:
  - the language picker, a bottom sheet (e.g. a card's sheet) and a dialog over the bar: the bar steps aside, and the modal's own buttons and fields are all visible;
  - the app tour highlights the flag, Cards and Learn where they are on the glass bar;
  - VoiceOver (Accessibility Inspector) reaches the four items with a list scrolled under the bar;
  - a turning card stays behind the bar.
  Take a screenshot of the bar over scrolled content, light and dark.
- [ ] **Step 3: Commit** `app/lib/src/app_router.dart` by path, message `"iPhone: the glass bar steps aside for sheets and dialogs"`.
- [ ] **Step 4: Push.** `make hooks` if not yet done for this clone; `cd app && flutter analyze --no-fatal-infos && flutter test`; then `git push origin development`.

Not covered: iOS below 26 (no older simulator runtime installed here); the package's own fallback bar is used there. Check on a device with iOS 18 if one is at hand.
