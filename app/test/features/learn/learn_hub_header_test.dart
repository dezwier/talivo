import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_header.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/pump_app.dart';

void main() {
  test('greeting follows time of day', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      cardsHubGreetingLabel(l10n, DateTime(2026, 9, 1, 8)),
      l10n.cardsGreetingMorning,
    );
    expect(
      cardsHubGreetingLabel(l10n, DateTime(2026, 9, 1, 15)),
      l10n.cardsGreetingAfternoon,
    );
    expect(
      cardsHubGreetingLabel(l10n, DateTime(2026, 9, 1, 21)),
      l10n.cardsGreetingEvening,
    );
  });

  test('intro line uses the learning language name', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      cardsHubIntroSubtitle(l10n, 'Lithuanian'),
      'Build your Lithuanian vocabulary',
    );
    expect(cardsHubIntroSubtitle(l10n, null), l10n.cardsHubIntroGeneric);
  });

  testWidgets('header shows greeting, flag and Tips, no My cards',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      LearnHubHeader(
        onTipsPressed: () {},
        now: DateTime(2026, 9, 1, 15),
        languageNameOverride: 'Lithuanian',
        languageCodeOverride: 'lt',
      ),
    );
    await tester.pumpAndSettle();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(LearnHubHeader)))!;
    expect(find.byType(TipsBadgeButton), findsOneWidget);
    expect(find.text(l10n.cardsGreetingAfternoon), findsOneWidget);
    expect(find.text('Build your Lithuanian vocabulary'), findsOneWidget);
    expect(find.byType(LanguageFlagWidget), findsOneWidget);
    expect(find.text(l10n.cardsMyCards), findsNothing);
  });

  testWidgets(
      'the greeting is as tall without Tips (Theory) as with it (Vocabulary), so both Learn hubs line up',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HubGreeting(
            key: const ValueKey('with'),
            subtitle: 'Build your Lithuanian vocabulary',
            languageCode: 'lt',
            now: DateTime(2026, 9, 1, 15),
            trailing: TipsBadgeButton(onPressed: () {}),
          ),
          HubGreeting(
            key: const ValueKey('without'),
            subtitle: 'Learn the basics of Lithuanian',
            languageCode: 'lt',
            now: DateTime(2026, 9, 1, 15),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    final withTips = tester.getSize(find.byKey(const ValueKey('with')));
    final without = tester.getSize(find.byKey(const ValueKey('without')));
    expect(without.height, withTips.height);
  });
}
