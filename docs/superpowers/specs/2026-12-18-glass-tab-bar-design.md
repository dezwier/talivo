# Glass tab bar on iPhone

## Why

On iOS 26, Apple's own apps (and WhatsApp) have a floating Liquid Glass tab bar: a frosted capsule that the content scrolls under, with a lens that slides between tabs. Talivo's bar is a solid strip that looks dated next to them. The user wants Talivo to look like that.

## Goals

- On iPhone with iOS 26, the home bar (flag, Cards, Learn, Profile) is Apple's real tab bar, glass and all.
- Content scrolls under it, so the glass has something to show.
- The flag still opens the language picker and is never the selected item.

## Non-goals

- Android keeps today's bar.
- No glass elsewhere (top bar, sheets, buttons).
- Encyclopia, Mesozoica, Cycle Travels: unchanged.

## Anti-goals

- A bar that looks like glass but feels off: wrong colours, a selected flag, lists whose last row hides under the bar.
- Breaking the app tour's highlight of the bar items, or the picker growing out of the flag.

## Approaches

1. **Apple's real bar via a package (picked by the user).** Exact look and feel; iOS 26+ only; Apple decides the unselected colour; no icon pulse; young native package.
2. Glass drawn in Flutter with a shader. Close but never identical; Android too; keeps everything; GPU cost.
3. Blur plus tint. Cheap, no lens; does not look like the reference.

## Decided

- Package: `cupertino_native_better` (`CNTabBar`, a Flutter widget over a native `UITabBar`, `currentIndex` + `onTap`). It is the only candidate whose items take an image (the flag) and an `onPressed` that runs without selecting the item. The others are SF-Symbol-only and have no such tap. *My call, from comparing four packages.*
- On iOS the bar is `CNTabBar`; below iOS 26 the package draws a `CupertinoTabBar` itself, close to today's iOS bar. Android keeps `BottomNavigationBar`. *My call.*
- The home `Scaffold` extends its body under the bar on iOS; each tab's scrolling content gets the bar's height as bottom padding. *My call.*
- Icons become SF Symbols (`rectangle.stack`, `graduationcap`, `person`, with `.fill` when selected); the flag is an image item. The selected tint is the theme's `onSurface`, as today. *My call.*
- The icon pulse on select goes on iOS 26; Apple's own bounce replaces it. *My call.*
- `CNTabBarRouteObserver` goes on the app's navigator so the bar steps aside for sheets and dialogs. *My call.*

## Left to check first (a short spike on the iOS 26.2 simulator)

- The flag draws in full colour, not tinted as a template image.
- Tapping the flag opens the picker and the selected tab does not change; the flag's index shift (tabs start at 1) holds.
- The tour's item anchors and the picker's flag anchor still line up over the native items (they are invisible boxes laid over the bar; the iOS 26 capsule spaces items its own way).
- Toasts still float above the bar (`AppSnackbarBottomObstruction`).
- VoiceOver reaches the bar over a scrolling list (an open Flutter issue, flutter/flutter#194389).

If the flag cannot be drawn in colour or the tap cannot avoid selecting it, we stop and come back with options before building further.

## Left to the builder

Which tab screens need bottom padding and how they get it; the bar height to pad by; how the anchors are measured.
