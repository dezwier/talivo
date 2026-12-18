import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_account/lfd_account.dart' show LfdAvatar;
import 'package:lfd_ui/lfd_ui.dart' show AboveTurningCards;

import 'package:archipelago/src/common_widgets/apple_glass.dart';
import 'package:archipelago/src/app_home_bottom_nav.dart';
import 'package:archipelago/src/common_widgets/learning_language_popup.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

import 'support/pump_app.dart';

Language _language(String code, String name) => Language(
    code: code, name: name, hasGender: false, hasMultipleArticles: false);

void main() {
  Widget bar({
    required List<GlobalKey> keys,
    required List<String> labels,
    ValueChanged<int>? onTap,
    void Function(BuildContext context)? onLanguageTap,
    GlobalKey? flagAnchor,
    String? languageCode = 'it',
    Object? avatarSeed,
    String? avatarId,
    int currentIndex = 1,
  }) {
    return Builder(builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      labels
        ..clear()
        ..addAll([l10n.navCards, l10n.navLearn, l10n.navProfile, 'Italian']);
      // Full width, as a Scaffold's bottom bar is.
      return Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
            width: double.infinity,
            child: AppHomeBottomNav(
              currentIndex: currentIndex,
              navPulseTicks: const [0, 0, 0],
              onTap: onTap ?? (_) {},
              l10n: l10n,
              languageCode: languageCode,
              languageLabel: 'Italian',
              onLanguageTap: () => onLanguageTap?.call(context),
              itemKeys: keys,
              languageFlagAnchor: flagAnchor,
              avatarId: avatarId,
              avatarSeed: avatarSeed,
            )),
      );
    });
  }

  testWidgets(
      'four items: the language on the left, then Cards, Learn, Profile, a key over each',
      (tester) async {
    final keys = List<GlobalKey>.generate(
        AppHomeBottomNav.itemCount, (_) => GlobalKey());
    final labels = <String>[];
    await tester.pumpWidget(localizedApp(bar(keys: keys, labels: labels)));

    expect(AppHomeBottomNav.itemCount, 4);
    expect(find.byType(BottomNavigationBar), findsOneWidget);
    expect(
        tester
            .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
            .items,
        hasLength(4));
    for (var i = 0; i < 4; i++) {
      final anchor = tester.getRect(find.byKey(keys[i]));
      final label = tester.getCenter(find.text(labels[i]));
      expect(anchor.contains(label), isTrue, reason: labels[i]);
    }
    expect(find.byKey(const ValueKey<String>(AppHomeBottomNav.languageFlagKey)),
        findsOneWidget);
    final xs = [
      tester.getCenter(find.text('Italian')).dx,
      for (final label in labels.take(3)) tester.getCenter(find.text(label)).dx,
    ];
    expect(xs, [...xs]..sort(),
        reason: 'left to right: the language, Cards, Learn, Profile');
    expect(
        tester
            .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
            .currentIndex,
        2,
        reason: 'Learn (tab 1) is the third item');
    expect(
        find.byKey(const ValueKey<String>(AppHomeBottomNav.glassFadeKey)),
        findsNothing,
        reason: 'a solid bar needs no fade behind it');
  });

  testWidgets(
      'the language item opens one picker, grown out of the flag, not a tab',
      (tester) async {
    final keys = List<GlobalKey>.generate(
        AppHomeBottomNav.itemCount, (_) => GlobalKey());
    final flag = GlobalKey();
    final tapped = <int>[];
    final results = <String?>[];
    await tester.pumpWidget(localizedApp(bar(
      keys: keys,
      labels: [],
      onTap: tapped.add,
      flagAnchor: flag,
      onLanguageTap: (context) async {
        final box = flag.currentContext!.findRenderObject()! as RenderBox;
        results.add(await showLearningLanguagePopup(
          context,
          anchor: box.localToGlobal(Offset.zero) & box.size,
          languages: [
            _language('it', 'Italian'),
            _language('lt', 'Lithuanian'),
            _language('nl', 'Dutch')
          ],
          selectedCode: 'it',
          sortMetrics: const {
            'it': LanguageLearningSortMetrics(wordsLearned: 4)
          },
        ));
      },
    )));
    final flagRect = tester.getRect(find.byKey(flag));

    Future<void> open() async {
      await tester.tap(
          find.byKey(const ValueKey<String>(AppHomeBottomNav.languageFlagKey)));
      await tester.pumpAndSettle();
    }

    await open();
    expect(tapped, isEmpty);
    expect(find.byKey(const ValueKey<String>(LearningLanguagePopup.popupKey)),
        findsOneWidget);
    // Every language once in its section, the one learned once more on top; above the flag.
    expect(find.byKey(ValueKey<String>(LearningLanguagePopup.flagKey('it'))),
        findsNWidgets(2));
    expect(find.byKey(ValueKey<String>(LearningLanguagePopup.flagKey('nl'))),
        findsOneWidget);
    final lt = tester.getRect(
        find.byKey(ValueKey<String>(LearningLanguagePopup.flagKey('lt'))));
    expect(lt.bottom, lessThan(flagRect.top));
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));

    await tester
        .tap(find.byKey(ValueKey<String>(LearningLanguagePopup.flagKey('lt'))));
    await tester.pumpAndSettle();
    await open();
    await tester.tap(
        find.byKey(const ValueKey<String>(LearningLanguagePopup.closeKey)));
    await tester.pumpAndSettle();
    expect(results, ['lt', null]);
    expect(find.byKey(const ValueKey<String>(LearningLanguagePopup.popupKey)),
        findsNothing);

    await tester.tap(find.text(
        AppLocalizations.of(tester.element(find.byType(AppHomeBottomNav)))!
            .navProfile));
    await tester.pump();
    expect(tapped, [2]);
  });
  testWidgets(
      'Profile shows the signed-in user\'s avatar, ringed when it is the tab open',
      (tester) async {
    final keys = List<GlobalKey>.generate(
        AppHomeBottomNav.itemCount, (_) => GlobalKey());
    await tester.pumpWidget(localizedApp(
        bar(keys: keys, labels: [], avatarId: 'a07', avatarSeed: 'u1')));
    final avatar = tester.widget<LfdAvatar>(find.byType(LfdAvatar));
    expect([avatar.id, avatar.seed], ['a07', 'u1']);
    expect(find.byIcon(Icons.person_outline), findsNothing);
    expect(find.byKey(const ValueKey<String>(AppHomeBottomNav.profileRingKey)),
        findsNothing);

    await tester.pumpWidget(localizedApp(bar(
        keys: keys,
        labels: [],
        avatarId: 'a07',
        avatarSeed: 'u1',
        currentIndex: 2)));
    expect(find.byKey(const ValueKey<String>(AppHomeBottomNav.profileRingKey)),
        findsOneWidget);
  });

  testWidgets('signed out, Profile keeps the person icon', (tester) async {
    final keys = List<GlobalKey>.generate(
        AppHomeBottomNav.itemCount, (_) => GlobalKey());
    await tester.pumpWidget(localizedApp(bar(keys: keys, labels: [])));
    expect(find.byType(LfdAvatar), findsNothing);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
  });

  group('on iOS', () {
    final ios = TargetPlatformVariant.only(TargetPlatform.iOS);
    List<GlobalKey> newKeys() => List<GlobalKey>.generate(
        AppHomeBottomNav.itemCount, (_) => GlobalKey());
    CNTabBar glassBar(WidgetTester tester) =>
        tester.widget<CNTabBar>(find.byType(CNTabBar));
    setUp(() => AppleGlass.debugNativeGlass = true);
    tearDown(() => AppleGlass.debugNativeGlass = null);
    // The bar runs timers for up to 500 ms after it starts (cupertino_native_better).
    Future<void> pumpBar(WidgetTester tester, Widget widget) async {
      await tester.pumpWidget(localizedApp(widget));
      await tester.pump(const Duration(milliseconds: 600));
    }

    testWidgets('the bar is the native glass bar: flag, Cards, Learn, Profile',
        (tester) async {
      await pumpBar(tester, bar(keys: newKeys(), labels: []));

      expect(find.byType(CNTabBar), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing);
      final items = glassBar(tester).items;
      expect(items, hasLength(4));
      expect(items[0].imageAsset!.assetPath, 'assets/languages/it.png');
      expect(items[0].imageAsset!.size, 32,
          reason:
              'a flag is wide and low: as wide as the widest tab icon, it reads as big');
      expect([for (final item in items.skip(1)) item.icon!.name],
          ['rectangle.stack', 'graduationcap', 'person']);
      expect([for (final item in items.skip(1)) item.activeIcon!.name],
          ['rectangle.stack.fill', 'graduationcap.fill', 'person.fill']);
      expect(glassBar(tester).currentIndex, 2,
          reason: 'Learn (tab 1) is the third item');
    }, variant: ios);

    testWidgets('the flag opens the picker and is never a tab', (tester) async {
      final tapped = <int>[];
      var languageTaps = 0;
      await pumpBar(
          tester,
          bar(
            keys: newKeys(),
            labels: [],
            onTap: tapped.add,
            onLanguageTap: (_) => languageTaps++,
          ));

      glassBar(tester).items[0].onPressed!();
      expect(languageTaps, 1);
      expect(tapped, isEmpty);
      glassBar(tester).onTap(3);
      expect(tapped, [2], reason: 'bar item 3 is Profile, tab 2');
    }, variant: ios);

    testWidgets('a language without a flag shows the globe', (tester) async {
      for (final code in [null, '', 'zz']) {
        await pumpBar(
            tester, bar(keys: newKeys(), labels: [], languageCode: code));
        final flag = glassBar(tester).items[0];
        expect(flag.imageAsset, isNull, reason: '$code');
        expect(flag.icon!.name, 'globe', reason: '$code');
        expect(flag.onPressed, isNotNull, reason: '$code');
      }
    }, variant: ios);

    testWidgets('a new learning language swaps the flag', (tester) async {
      final keys = newKeys();
      await pumpBar(tester, bar(keys: keys, labels: []));
      await pumpBar(tester, bar(keys: keys, labels: [], languageCode: 'fr'));
      expect(glassBar(tester).items[0].imageAsset!.assetPath,
          'assets/languages/fr.png');
    }, variant: ios);

    testWidgets('a key over each item, the flag anchor over the flag',
        (tester) async {
      final keys = newKeys();
      final flag = GlobalKey();
      await pumpBar(tester, bar(keys: keys, labels: [], flagAnchor: flag));

      final rects = [for (final key in keys) tester.getRect(find.byKey(key))];
      final flagRect = tester.getRect(find.byKey(flag));
      expect(flagRect, rects[AppHomeBottomNav.languageItem]);
      for (final rect in rects) {
        expect(rect.width, greaterThan(0));
        expect(flagRect.left, lessThanOrEqualTo(rect.left));
      }
    }, variant: ios);

    testWidgets('a card being turned is drawn under the glass bar, not over it',
        (tester) async {
      await pumpBar(tester, bar(keys: newKeys(), labels: []));
      // The bar rides above turning cards (lfd_ui), as the floating buttons do.
      expect(
          find.ancestor(
              of: find.byType(CNTabBar),
              matching: find.byType(AboveTurningCards)),
          findsOneWidget);
    }, variant: ios);

    testWidgets(
        'a soft fade of the page colour lies behind the bar, from a little above it',
        (tester) async {
      await pumpBar(tester, bar(keys: newKeys(), labels: []));
      final fade =
          find.byKey(const ValueKey<String>(AppHomeBottomNav.glassFadeKey));
      expect(fade, findsOneWidget);

      final fadeRect = tester.getRect(fade);
      final barRect = tester.getRect(find.byType(CNTabBar));
      expect([fadeRect.left, fadeRect.right, fadeRect.bottom],
          [barRect.left, barRect.right, barRect.bottom]);
      expect(fadeRect.top, lessThan(barRect.top),
          reason: 'it starts a little above the bar');

      // Behind the bar (drawn before it), and it takes no taps.
      final elements = tester.allElements.toList();
      expect(elements.indexOf(tester.element(fade)),
          lessThan(elements.indexOf(tester.element(find.byType(CNTabBar)))));
      expect(tester.widget<IgnorePointer>(fade).ignoring, isTrue);

      final gradient = (tester
              .widget<DecoratedBox>(find.descendant(
                  of: fade, matching: find.byType(DecoratedBox)))
              .decoration as BoxDecoration)
          .gradient! as LinearGradient;
      final page = Theme.of(tester.element(fade)).scaffoldBackgroundColor;
      expect(gradient.colors.first.a, 0, reason: 'clear at the top');
      expect(gradient.colors.last, page.withValues(alpha: 0.6),
          reason: 'the glass still shows the content through it');
    }, variant: ios);

    testWidgets('the anchors sit on the items where Apple\'s bar reports them',
        (tester) async {
      final keys = newKeys();
      final flag = GlobalKey();
      await pumpBar(tester, bar(keys: keys, labels: [], flagAnchor: flag));

      // The iOS 26 capsule is narrower than the bar: its items are not at an even split.
      final barRect = tester.getRect(find.byType(CNTabBar));
      final icons = [
        for (final x in [80.0, 230.0, 380.0, 530.0])
          Rect.fromLTWH(barRect.left + x, barRect.top + 20, 28, 24),
      ];
      glassBar(tester).onItemFrames!(icons);
      await tester.pump();

      expect(tester.getRect(find.byKey(flag)), icons[0],
          reason: 'the picker opens from the flag');
      for (var i = 0; i < 4; i++) {
        final tab = i == 0 ? AppHomeBottomNav.languageItem : i - 1;
        expect(tester.getRect(find.byKey(keys[tab])).contains(icons[i].center),
            isTrue,
            reason: 'tour key $tab over bar item $i');
      }

      glassBar(tester).onItemFrames!(null);
      await tester.pump();
      expect(tester.getRect(find.byKey(flag)).width, greaterThan(0),
          reason: 'without frames, back to an even split');
    }, variant: ios);
  });

  testWidgets(
      'below iOS 26 on iPhone: the Cupertino bar, the flag drawn by the app',
      (tester) async {
    AppleGlass.debugNativeGlass = false;
    addTearDown(() => AppleGlass.debugNativeGlass = null);
    final keys = List<GlobalKey>.generate(
        AppHomeBottomNav.itemCount, (_) => GlobalKey());
    await tester.pumpWidget(localizedApp(bar(keys: keys, labels: [])));

    expect(find.byType(CNTabBar), findsNothing);
    expect(find.byType(CupertinoTabBar), findsOneWidget);
    expect(
        tester
            .widget<CupertinoTabBar>(find.byType(CupertinoTabBar))
            .currentIndex,
        2);
    expect(find.byKey(const ValueKey<String>(AppHomeBottomNav.languageFlagKey)),
        findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
