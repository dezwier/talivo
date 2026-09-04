import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/screen_title_text.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_catalog_versions_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_title_row.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('title row matches Cards: Course label, versions, and Tips',
      (tester) async {
    var tips = 0;
    String? model;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseTitleRow(
            catalogModels: const [
              'gemini-3.1-pro-preview',
              'gemini-2.5-pro',
            ],
            catalogModel: 'gemini-2.5-pro',
            onSelectCatalogModel: (value) => model = value,
            onTipsPressed: () => tips += 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      find.text(
        '${l10n.navCourse}${ScreenTitleText.separator}'
        '${l10n.cefrTrackTheoryTitle}',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.route_rounded), findsOneWidget);
    expect(find.byType(CourseCatalogVersionsButton), findsOneWidget);
    expect(find.byType(TipsBadgeButton), findsOneWidget);

    await tester.tap(find.byType(TipsBadgeButton));
    expect(tips, 1);

    await tester.tap(find.byIcon(Icons.layers_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gemini-3.1-pro-preview'));
    await tester.pumpAndSettle();
    expect(model, 'gemini-3.1-pro-preview');
  });

  testWidgets('versions button is omitted when there is only one model',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseTitleRow(
            catalogModels: const ['gemini-2.5-pro'],
            catalogModel: 'gemini-2.5-pro',
            onSelectCatalogModel: (_) {},
            onTipsPressed: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CourseCatalogVersionsButton), findsNothing);
    expect(find.byType(TipsBadgeButton), findsOneWidget);
  });
}
