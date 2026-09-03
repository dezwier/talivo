import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_shortcut_cards.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('shortcut cards open catalog and favorites', (tester) async {
    var catalog = 0;
    GrammarCatalogFeature? opened;
    final favorite = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.cases',
      articleTitle: 'Starred article',
      articleDescription: 'A saved grammar article',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
      articleFavorite: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseShortcutCards(
            favorites: [favorite],
            onOpenCatalog: () => catalog += 1,
            onOpenFavorite: (feature) => opened = feature,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.courseFullCatalogTitle), findsOneWidget);
    expect(find.text(l10n.courseFullCatalogSubtitle), findsOneWidget);
    expect(find.text(l10n.courseFavoritesSavedCount(1)), findsOneWidget);

    final catalogIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const ValueKey('course-open-catalog')),
        matching: find.byIcon(Icons.view_carousel_rounded),
      ),
    );
    expect(catalogIcon.color, Colors.white);

    final favoriteIcon = tester.widget<Icon>(find.byIcon(Icons.star_rounded));
    expect(favoriteIcon.color, Colors.white);

    await tester.tap(find.byKey(const ValueKey('course-open-catalog')));
    expect(catalog, 1);

    await tester.tap(find.text(l10n.grammarCatalogFavoritesSectionTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Starred article'));
    await tester.pumpAndSettle();
    expect(opened?.id, 7);
  });
}
