import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_catalog_update_chip.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('update chip is hidden when not offered', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: SizedBox.shrink()),
      ),
    );

    expect(find.byType(CourseCatalogUpdateChip), findsNothing);
    expect(find.byIcon(Icons.update_rounded), findsNothing);
  });

  testWidgets('update chip confirms then calls onboard callback', (tester) async {
    var confirmed = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseCatalogUpdateChip(
            onConfirmed: () async {
              confirmed += 1;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.update_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.update_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Update course catalog?'), findsOneWidget);
    expect(
      find.text(
        'A newer catalog is available. Your favorites and reading progress will carry over.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();

    expect(confirmed, 1);
    expect(find.text('Update course catalog?'), findsNothing);
  });

  testWidgets('update chip cancel does not onboard', (tester) async {
    var confirmed = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseCatalogUpdateChip(
            onConfirmed: () async {
              confirmed += 1;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.update_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(confirmed, 0);
  });
}
