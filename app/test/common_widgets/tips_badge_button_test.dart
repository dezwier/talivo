import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('Tips badge shows lamp icon and Tips label', (tester) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: TipsBadgeButton(
            onPressed: () => pressed = true,
          ),
        ),
      ),
    );

    expect(find.text('Tips'), findsOneWidget);
    expect(find.byIcon(Icons.lightbulb_outline), findsOneWidget);

    await tester.tap(find.text('Tips'));
    expect(pressed, isTrue);
  });
}
