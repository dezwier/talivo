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
  final read = coursePracticeReadArticles(articles);

  test('default filter includes every read article, including new reads', () {
    const filter = CoursePracticeFilter.empty;
    expect(coursePracticeIncludedIds(filter, articles), [1, 2, 3]);
    expect(coursePracticeSelectedCount(filter, read), 3);
    expect(coursePracticeFilterIsModified(filter, readArticles: read), isFalse);
  });

  test('CEFR tap selects or unselects that level without hiding others', () {
    var filter = coursePracticeFilterToggleCefr(
      filter: CoursePracticeFilter.empty,
      cefr: 'A2',
      readArticles: read,
    );
    expect(coursePracticeIncludedIds(filter, articles), [1, 2]);
    expect(
        coursePracticeCefrFullySelected(filter, cefr: 'A1', readArticles: read),
        isTrue);
    expect(
        coursePracticeCefrFullySelected(filter, cefr: 'A2', readArticles: read),
        isFalse);
    filter = coursePracticeFilterToggleCefr(
      filter: filter,
      cefr: 'A2',
      readArticles: read,
    );
    expect(coursePracticeIncludedIds(filter, articles), [1, 2, 3]);
  });

  test('favorites button selects starred articles and keeps others', () {
    final filter = coursePracticeFilterSelectFavorites(
      filter: const CoursePracticeFilter(excludedIds: {1, 2, 3}),
      readArticles: read,
    );
    expect(coursePracticeIncludedIds(filter, articles), [1, 3]);
  });

  test('select all and deselect all', () {
    final none = coursePracticeFilterDeselectAll(read);
    expect(coursePracticeIncludedIds(none, articles), isEmpty);
    expect(coursePracticeAllSelected(none, read), isFalse);
    final all = coursePracticeFilterSelectAll();
    expect(coursePracticeIncludedIds(all, articles), [1, 2, 3]);
    expect(coursePracticeAllSelected(all, read), isTrue);
  });

  test('excluded ids stay out until re-checked; unread never included', () {
    const filter = CoursePracticeFilter(excludedIds: {2});
    expect(coursePracticeIncludedIds(filter, articles), [1, 3]);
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

  test('store remembers excluded ids per user and language pair', () async {
    SharedPreferences.setMockInitialValues({});
    const store = CoursePracticeFilterStore();
    const saved = CoursePracticeFilter(excludedIds: {9});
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
  });
}
