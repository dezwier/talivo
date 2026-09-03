import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_articles_drawer.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_favorites_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('favorites button opens a bottom drawer with article titles',
      (tester) async {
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
    final other = GrammarCatalogFeature(
      id: 8,
      name: 'syntax.word_order',
      articleTitle: 'Another star',
      articleDescription: 'A second saved article',
      cefr: 'A2',
      lemmaCount: 0,
      step: 2,
      articleFavorite: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseFavoritesButton(
            favorites: [favorite, other],
            onOpenFeature: (feature) => opened = feature,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('course-articles-drawer')), findsOneWidget);
    expect(find.textContaining('Starred article'), findsOneWidget);
    expect(find.textContaining('Another star'), findsOneWidget);

    await tester.tap(find.textContaining('Starred article'));
    await tester.pumpAndSettle();

    expect(opened?.id, 7);
    expect(find.byKey(const ValueKey('course-articles-drawer')), findsNothing);
  });

  testWidgets('empty favorites drawer shows the subtitle', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseFavoritesButton(
            favorites: [],
            onOpenFeature: _noop,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('course-articles-drawer')), findsOneWidget);
    expect(
      find.text('Collect your favorite articles here'),
      findsOneWidget,
    );
  });
}

void _noop(GrammarCatalogFeature feature) {}
