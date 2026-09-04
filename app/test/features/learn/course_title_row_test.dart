import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('hub greeting shows Tips to the right of Good morning',
      (tester) async {
    var tips = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: HubGreeting(
            now: DateTime(2026, 9, 1, 8),
            subtitle: 'Learn Lithuanian foundations',
            trailing: TipsBadgeButton(
              onPressed: () => tips += 1,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.cardsGreetingMorning), findsOneWidget);
    expect(find.byType(TipsBadgeButton), findsOneWidget);
    expect(
      tester.getCenter(find.text(l10n.cardsGreetingMorning)).dx,
      lessThan(tester.getCenter(find.byType(TipsBadgeButton)).dx),
    );

    await tester.tap(find.byType(TipsBadgeButton));
    expect(tips, 1);
  });
}
