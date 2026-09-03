import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_practice_filter.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_practice_filter_sheet.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

GrammarCatalogFeature _article({
  required int id,
  required String cefr,
  bool favorite = false,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'feature.$id',
    articleTitle: 'Article $id',
    articleDescription: '',
    cefr: cefr,
    lemmaCount: 1,
    articleRead: true,
    articleFavorite: favorite,
  );
}

void main() {
  testWidgets('favorites button selects starred articles without hiding others',
      (tester) async {
    CoursePracticeFilter current = const CoursePracticeFilter(
      excludedIds: {1, 2, 3},
    );
    final articles = [
      _article(id: 1, cefr: 'A1', favorite: true),
      _article(id: 2, cefr: 'A1'),
      _article(id: 3, cefr: 'A2', favorite: true),
    ];

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CoursePracticeFilterSheet(
            readArticles: articles,
            initial: current,
            scrollController: ScrollController(),
            onChanged: (next) => current = next,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Switch), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('course-practice-filter-favorites')),
    );
    await tester.pumpAndSettle();
    expect(coursePracticeIncludedIds(current, articles), [1, 3]);

    await tester.tap(
      find.byKey(const ValueKey('course-practice-filter-articles')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('course-practice-filter-article-2')),
        findsOneWidget);
  });

  testWidgets('select all becomes deselect all once everything is selected',
      (tester) async {
    CoursePracticeFilter current = const CoursePracticeFilter(excludedIds: {2});
    final articles = [
      _article(id: 1, cefr: 'A1'),
      _article(id: 2, cefr: 'A2'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CoursePracticeFilterSheet(
            readArticles: articles,
            initial: current,
            scrollController: ScrollController(),
            onChanged: (next) => current = next,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.coursePracticeFilterSelectAll), findsOneWidget);
    expect(
        find.text(l10n.coursePracticeFilterSelectedCount(1)), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('course-practice-filter-select-all')),
    );
    await tester.pumpAndSettle();
    expect(coursePracticeIncludedIds(current, articles), [1, 2]);
    expect(find.text(l10n.coursePracticeFilterDeselectAll), findsOneWidget);
    expect(
        find.text(l10n.coursePracticeFilterSelectedCount(2)), findsOneWidget);
  });

  testWidgets(
      'article checkbox excludes a read article; level stays on title row',
      (tester) async {
    CoursePracticeFilter current = CoursePracticeFilter.empty;
    final articles = [
      _article(id: 1, cefr: 'A1'),
      _article(id: 2, cefr: 'A2'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            height: 800,
            child: CoursePracticeFilterSheet(
              readArticles: articles,
              initial: current,
              scrollController: ScrollController(),
              onChanged: (next) => current = next,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('course-practice-filter-articles')),
    );
    await tester.pumpAndSettle();

    final row = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('course-practice-filter-article-2')),
    );
    expect(row.subtitle, isNull);
    expect(row.title, isA<Row>());

    await tester.tap(
      find.byKey(const ValueKey('course-practice-filter-article-2')),
    );
    await tester.pumpAndSettle();
    expect(current.excludedIds, {2});
    expect(coursePracticeIncludedIds(current, articles), [1]);
  });
}
