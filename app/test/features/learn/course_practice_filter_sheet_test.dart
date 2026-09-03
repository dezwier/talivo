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
  testWidgets('favorites selects only starred lessons; list stays expanded',
      (tester) async {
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

    expect(find.byType(ExpansionTile), findsNothing);
    expect(find.byType(Switch), findsNothing);
    expect(find.byKey(const ValueKey('course-practice-filter-article-2')),
        findsOneWidget);

    final selectAllLeft = tester
        .getTopLeft(
          find.byKey(const ValueKey('course-practice-filter-select-all')),
        )
        .dx;
    final favoritesLeft = tester
        .getTopLeft(
          find.byKey(const ValueKey('course-practice-filter-favorites')),
        )
        .dx;
    expect(selectAllLeft, lessThan(favoritesLeft));

    await tester.tap(
      find.byKey(const ValueKey('course-practice-filter-favorites')),
    );
    await tester.pumpAndSettle();
    expect(coursePracticeIncludedIds(current, articles), [1, 3]);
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
      'lesson checkbox excludes a read lesson; level stays on title row',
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

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.coursePracticeFilterArticles), findsOneWidget);

    final row = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('course-practice-filter-article-2')),
    );
    expect(row.subtitle, isNull);
    expect(row.title, isA<Row>());
    final titleChildren = (row.title! as Row).children;
    expect(titleChildren.last, isA<Text>());
    expect((titleChildren.last as Text).data, 'A2');

    await tester.tap(
      find.byKey(const ValueKey('course-practice-filter-article-2')),
    );
    await tester.pumpAndSettle();
    expect(current.excludedIds, {2});
    expect(coursePracticeIncludedIds(current, articles), [1]);
  });
}
