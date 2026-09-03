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
  testWidgets('favorites toggle autoselects starred articles', (tester) async {
    CoursePracticeFilter current = CoursePracticeFilter.empty;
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

    await tester.tap(
      find.byKey(const ValueKey('course-practice-filter-favorites')),
    );
    await tester.pumpAndSettle();
    expect(current.favoritesOnly, isTrue);
    expect(current.excludedIds, isEmpty);
    expect(coursePracticeIncludedIds(current, articles), [1, 3]);
  });

  testWidgets('article checkbox excludes a read article', (tester) async {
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
    await tester.tap(
      find.byKey(const ValueKey('course-practice-filter-article-2')),
    );
    await tester.pumpAndSettle();
    expect(current.excludedIds, {2});
    expect(coursePracticeIncludedIds(current, articles), [1]);
  });
}
