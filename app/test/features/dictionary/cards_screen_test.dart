import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_title_bar.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_header.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/cards_screen_harness.dart';
import '../../support/pump_app.dart';

void main() {
  testWidgets('Cards tab opens straight on the card list', (tester) async {
    final harness = CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester);

    expect(
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(CardsTitleBar),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey<String>('learn-hub-list')), findsNothing);
    expect(find.byType(LearnHubHeader), findsNothing);
  });

  testWidgets('Learn tab has the hub without My cards', (tester) async {
    final harness = CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester, learn: true);

    expect(
        find.byKey(const ValueKey<String>('learn-hub-list')), findsOneWidget);
    expect(find.byType(LearnHubHeader), findsOneWidget);
    expect(find.byType(CardsTitleBar), findsNothing);
  });

  testWidgets('scrollToTop returns the Learn hub list to the start',
      (tester) async {
    final harness = CardsScreenHarness();
    addTearDown(harness.dispose);
    // A short screen: the hub is taller than it, so it scrolls.
    await harness.pump(tester, size: const Size(400, 560), learn: true);

    final listFinder = find.byKey(const ValueKey<String>('learn-hub-list'));
    final controller =
        tester.widget<SingleChildScrollView>(listFinder).controller!;
    await tester.drag(listFinder, const Offset(0, -300));
    await pumpHubFrames(tester);
    expect(controller.offset, greaterThan(0));

    harness.learnKey.currentState!.scrollToTop();
    await pumpHubFrames(tester);
    expect(controller.offset, 0);
  });

  testWidgets('Learn Tips starts at the due button, no My cards step',
      (tester) async {
    final harness = CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester,
        size: const Size(400, 1600), locale: const Locale('en'), learn: true);

    final l10n = lookupAppLocalizations(const Locale('en'));
    await tester.tap(find.byType(TipsBadgeButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(l10n.learnTutorialDueButton), findsOneWidget);
  });

  testWidgets('title bar shows the filtered card count once known',
      (tester) async {
    final count = ValueNotifier<int?>(null);
    addTearDown(count.dispose);
    final en = lookupAppLocalizations(const Locale('en'));
    await pumpLocalizedApp(tester, CardsTitleBar(cardCountListenable: count));
    await tester.pumpAndSettle();

    expect(find.text(en.cardsMyCards), findsOneWidget);
    expect(
        find.byKey(const ValueKey<String>('cards-title-count')), findsNothing);

    count.value = 42;
    await tester.pump();
    expect(find.text(en.cardsMyCardsCount(42)), findsOneWidget);
  });
}
