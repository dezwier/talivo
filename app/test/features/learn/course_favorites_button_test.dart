import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/header_list_overlay.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_favorites_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_list_overlay.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('favorites button opens an overlay with article titles',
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
    await tester.pump();
    final fade = tester.widget<FadeTransition>(
      find.byKey(const ValueKey<String>('header-list-overlay-fade')),
    );
    expect(fade.opacity.value, lessThan(1));
    await tester.pumpAndSettle();
    expect(fade.opacity.value, 1);

    expect(find.textContaining('Starred article'), findsOneWidget);
    expect(find.byType(HeaderListOverlaySeparator), findsOneWidget);
    final overlay = tester.widget<Material>(
      find.byKey(const ValueKey<String>('header-list-overlay')),
    );
    expect((overlay.shape as RoundedRectangleBorder).side.width, 1);
    expect(
      tester.getSize(find.byType(CourseArticleList)).width,
      closeTo(800 - 24, 1),
    );

    await tester.tap(find.textContaining('Starred article'));
    await tester.pumpAndSettle();

    expect(opened?.id, 7);
    expect(find.textContaining('Starred article'), findsNothing);
  });

  testWidgets('empty favorites overlay shows the subtitle', (tester) async {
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
      find.text('Collect your favorite articles here'),
      findsOneWidget,
    );
  });
}

void _noop(GrammarCatalogFeature feature) {}
