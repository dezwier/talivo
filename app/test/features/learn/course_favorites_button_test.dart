import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_shortcut_cards.dart';
import '../../support/pump_app.dart';
import '../../support/grammar_fixtures.dart';

void main() {
  testWidgets('favorites opens a bottom drawer with article titles',
      (tester) async {
    GrammarCatalogFeature? opened;
    final favorite = starredFeature();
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

    await pumpLocalizedApp(
      tester,
      CourseShortcutCards(
        favorites: [favorite, other],
        onOpenCatalog: () {},
        onOpenFavorite: (feature) => opened = feature,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('course-open-favorites')));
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
    await pumpLocalizedApp(
      tester,
      CourseShortcutCards(
        favorites: const [],
        onOpenCatalog: () {},
        onOpenFavorite: _noop,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('course-open-favorites')));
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
