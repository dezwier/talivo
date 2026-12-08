import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_hub_tab_bar.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/cards_screen_harness.dart';

void main() {
  testWidgets('Tips starts with a Cards intro, then My cards', (tester) async {
    final harness = CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester,
        size: const Size(400, 1600), locale: const Locale('en'));

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.byType(TipsBadgeButton), findsOneWidget);

    await tester.tap(find.byType(TipsBadgeButton));
    await tester.pump();
    await tester.pump();

    final introParts = l10n.cardsTutorialIntro.split('\n\n');
    expect(find.text(introParts.first), findsOneWidget);
    expect(find.text(introParts.sublist(1).join('\n\n')), findsOneWidget);

    Future<void> nextExpects(String message) async {
      await tester.tap(find.text(l10n.commonTutorialNext));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(message), findsOneWidget);
    }

    await nextExpects(l10n.cardsTutorialMyCards);
    await nextExpects(l10n.learnTutorialDueButton);
  });

  testWidgets('My cards overlay has no Tips control', (tester) async {
    final harness = CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester,
        size: const Size(400, 1600), locale: const Locale('en'));

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-hub-show-cards')));
    await tester.pump();
    await pumpHubFrames(tester);

    expect(
      find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(CardsMyCardsTitleBar),
        matching: find.byType(TipsBadgeButton),
      ),
      findsNothing,
    );
  });
}
