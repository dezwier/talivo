import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_catalog_versions_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('versions button is hidden when the title row does not include it',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SizedBox.shrink()),
      ),
    );

    expect(find.byType(CourseCatalogVersionsButton), findsNothing);
  });

  testWidgets('versions overlay lists models and selects one', (tester) async {
    String? chosen;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseCatalogVersionsButton(
            models: const [
              'gemini-3.1-pro-preview',
              'gemini-2.5-pro',
            ],
            selectedModel: 'gemini-2.5-pro',
            onSelectModel: (model) => chosen = model,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.layers_rounded));
    await tester.pumpAndSettle();

    expect(find.text('gemini-3.1-pro-preview'), findsOneWidget);
    expect(find.text('gemini-2.5-pro'), findsOneWidget);

    await tester.tap(find.text('gemini-3.1-pro-preview'));
    await tester.pumpAndSettle();

    expect(chosen, 'gemini-3.1-pro-preview');
    expect(find.text('gemini-3.1-pro-preview'), findsNothing);
  });
}
