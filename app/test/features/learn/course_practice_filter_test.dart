import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/learn/data/course_practice_filter_store.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_practice_filter.dart';

GrammarCatalogFeature _article({
  required int id,
  required String cefr,
  bool read = true,
  bool favorite = false,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'feature.$id',
    articleTitle: 'Article $id',
    articleDescription: '',
    cefr: cefr,
    lemmaCount: 1,
    articleRead: read,
    articleFavorite: favorite,
  );
}

void main() {
  final articles = [
    _article(id: 1, cefr: 'A1', favorite: true),
    _article(id: 2, cefr: 'A1'),
    _article(id: 3, cefr: 'A2', favorite: true),
    _article(id: 4, cefr: 'A2', read: false, favorite: true),
  ];

  test('default filter includes every read article, including new reads', () {
    const filter = CoursePracticeFilter.empty;
    expect(
      coursePracticeIncludedIds(filter, articles),
      [1, 2, 3],
    );
    expect(
      coursePracticeFilterIsModified(filter, readArticles: articles),
      isFalse,
    );
  });

  test('CEFR subset keeps matching read articles', () {
    const filter = CoursePracticeFilter(selectedCefrs: {'A1'});
    expect(
      coursePracticeIncludedIds(filter, articles),
      [1, 2],
    );
    expect(
      coursePracticeFilterIsModified(
        filter,
        readArticles: coursePracticeReadArticles(articles),
      ),
      isTrue,
    );
  });

  test('favorites-only autoselects favorited read articles', () {
    final filter = coursePracticeFilterToggleFavorite(
      filter: const CoursePracticeFilter(excludedIds: {1, 2}),
      favoritesOnly: true,
    );
    expect(filter.favoritesOnly, isTrue);
    expect(filter.excludedIds, isEmpty);
    expect(
      coursePracticeIncludedIds(filter, articles),
      [1, 3],
    );
  });

  test('turning favorites off leaves checkboxes as-is', () {
    const filtered = CoursePracticeFilter(
      favoritesOnly: true,
      excludedIds: {3},
    );
    final next = coursePracticeFilterToggleFavorite(
      filter: filtered,
      favoritesOnly: false,
    );
    expect(next.favoritesOnly, isFalse);
    expect(next.excludedIds, {3});
    expect(
      coursePracticeIncludedIds(next, articles),
      [1, 2],
    );
  });

  test('excluded ids stay out until re-checked; unread never included', () {
    const filter = CoursePracticeFilter(excludedIds: {2});
    expect(
      coursePracticeIncludedIds(filter, articles),
      [1, 3],
    );
    expect(
      coursePracticeIncludedIds(
        coursePracticeFilterToggleArticle(
          filter: filter,
          articleId: 2,
          included: true,
        ),
        articles,
      ),
      [1, 2, 3],
    );
  });

  test('CEFR toggle normalizes back to empty when all read levels are on', () {
    final readCefrs = coursePracticeReadCefrs(articles);
    var filter = coursePracticeFilterToggleCefr(
      filter: CoursePracticeFilter.empty,
      cefr: 'A2',
      readCefrs: readCefrs,
    );
    expect(filter.selectedCefrs, {'A1'});
    filter = coursePracticeFilterToggleCefr(
      filter: filter,
      cefr: 'A2',
      readCefrs: readCefrs,
    );
    expect(filter.selectedCefrs, isEmpty);
  });

  test('store remembers filter per user and language pair', () async {
    SharedPreferences.setMockInitialValues({});
    const store = CoursePracticeFilterStore();
    const saved = CoursePracticeFilter(
      selectedCefrs: {'A1'},
      favoritesOnly: true,
      excludedIds: {9},
    );
    await store.save(
      userId: 7,
      learningLanguageCode: 'it',
      nativeLanguageCode: 'en',
      filter: saved,
    );
    expect(
      await store.load(
        userId: 7,
        learningLanguageCode: 'it',
        nativeLanguageCode: 'en',
      ),
      saved,
    );
    expect(
      await store.load(
        userId: 8,
        learningLanguageCode: 'it',
        nativeLanguageCode: 'en',
      ),
      CoursePracticeFilter.empty,
    );
    expect(
      await store.load(
        userId: 7,
        learningLanguageCode: 'es',
        nativeLanguageCode: 'en',
      ),
      CoursePracticeFilter.empty,
    );
  });
}
