import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_shortcut_cards.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/pump_app.dart';
import '../../support/grammar_fixtures.dart';

void main() {
  testWidgets('shortcut card opens favorites and catalog', (tester) async {
    var catalog = 0;
    GrammarCatalogFeature? opened;
    final favorite = starredFeature();

    await pumpLocalizedApp(
      tester,
      CourseShortcutCards(
        favorites: [favorite],
        onOpenCatalog: () => catalog += 1,
        onOpenFavorite: (feature) => opened = feature,
      ),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.byKey(const ValueKey('course-open-favorites')), findsOneWidget);
    expect(find.byKey(const ValueKey('course-open-catalog')), findsOneWidget);
    expect(find.text(l10n.grammarCatalogFavoritesSectionTitle), findsOneWidget);
    expect(find.text(l10n.courseFullCatalogTitle), findsOneWidget);
    expect(find.text(l10n.courseFavoritesSavedCount(1)), findsNothing);

    await tester.tap(find.byKey(const ValueKey('course-open-catalog')));
    expect(catalog, 1);

    await tester.tap(find.byKey(const ValueKey('course-open-favorites')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Starred article'));
    await tester.pumpAndSettle();
    expect(opened?.id, 7);
  });
}
