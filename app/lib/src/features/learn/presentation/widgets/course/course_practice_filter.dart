import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';

/// Per-user selection of which read articles hub practice samples from.
///
/// Unchecked catalog ids are stored in [excludedIds]. New reads stay included.
class CoursePracticeFilter {
  const CoursePracticeFilter({this.excludedIds = const {}});

  static const empty = CoursePracticeFilter();

  final Set<int> excludedIds;

  CoursePracticeFilter copyWith({Set<int>? excludedIds}) {
    return CoursePracticeFilter(excludedIds: excludedIds ?? this.excludedIds);
  }

  Map<String, dynamic> toJson() {
    final ids = excludedIds.toList()..sort();
    return {'excluded_ids': ids};
  }

  factory CoursePracticeFilter.fromJson(Map<String, dynamic>? json) {
    if (json == null) return empty;
    final excluded = <int>{};
    final idsRaw = json['excluded_ids'];
    if (idsRaw is List) {
      for (final item in idsRaw) {
        if (item is int) {
          excluded.add(item);
        } else if (item is num) {
          excluded.add(item.toInt());
        }
      }
    }
    return CoursePracticeFilter(excludedIds: excluded);
  }

  @override
  bool operator ==(Object other) {
    if (other is! CoursePracticeFilter) return false;
    return _sameInts(excludedIds, other.excludedIds);
  }

  @override
  int get hashCode => Object.hashAll(excludedIds.toList()..sort());
}

bool _sameInts(Set<int> a, Set<int> b) {
  if (a.length != b.length) return false;
  return a.containsAll(b);
}

List<GrammarCatalogFeature> coursePracticeReadArticles(
  List<GrammarCatalogFeature> articles,
) {
  return [
    for (final feature in articles)
      if (feature.articleRead) feature,
  ];
}

Set<String> coursePracticeReadCefrs(List<GrammarCatalogFeature> articles) {
  return {
    for (final feature in articles)
      if (feature.articleRead) courseNormalizeCefr(feature.cefr),
  }..removeWhere((cefr) => cefr.isEmpty);
}

bool coursePracticeArticleSelected(
  CoursePracticeFilter filter,
  int articleId,
) {
  return !filter.excludedIds.contains(articleId);
}

List<GrammarCatalogFeature> resolveCoursePracticeArticles(
  CoursePracticeFilter filter,
  List<GrammarCatalogFeature> articles,
) {
  return [
    for (final feature in coursePracticeReadArticles(articles))
      if (coursePracticeArticleSelected(filter, feature.id)) feature,
  ];
}

List<int> coursePracticeIncludedIds(
  CoursePracticeFilter filter,
  List<GrammarCatalogFeature> articles,
) {
  return [
    for (final feature in resolveCoursePracticeArticles(filter, articles))
      feature.id,
  ];
}

int coursePracticeSelectedCount(
  CoursePracticeFilter filter,
  List<GrammarCatalogFeature> readArticles,
) {
  return coursePracticeIncludedIds(filter, readArticles).length;
}

bool coursePracticeFilterIsModified(
  CoursePracticeFilter filter, {
  required List<GrammarCatalogFeature> readArticles,
}) {
  final readIds = {for (final feature in readArticles) feature.id};
  return filter.excludedIds.any(readIds.contains);
}

bool coursePracticeAllSelected(
  CoursePracticeFilter filter,
  List<GrammarCatalogFeature> readArticles,
) {
  if (readArticles.isEmpty) return false;
  return coursePracticeSelectedCount(filter, readArticles) ==
      readArticles.length;
}

bool coursePracticeCefrFullySelected(
  CoursePracticeFilter filter, {
  required String cefr,
  required List<GrammarCatalogFeature> readArticles,
}) {
  final level = courseNormalizeCefr(cefr);
  var any = false;
  for (final feature in readArticles) {
    if (courseNormalizeCefr(feature.cefr) != level) continue;
    any = true;
    if (!coursePracticeArticleSelected(filter, feature.id)) return false;
  }
  return any;
}

CoursePracticeFilter coursePracticeFilterToggleArticle({
  required CoursePracticeFilter filter,
  required int articleId,
  required bool included,
}) {
  final next = Set<int>.from(filter.excludedIds);
  if (included) {
    next.remove(articleId);
  } else {
    next.add(articleId);
  }
  return filter.copyWith(excludedIds: next);
}

CoursePracticeFilter coursePracticeFilterToggleCefr({
  required CoursePracticeFilter filter,
  required String cefr,
  required List<GrammarCatalogFeature> readArticles,
}) {
  final level = courseNormalizeCefr(cefr);
  final ids = [
    for (final feature in readArticles)
      if (courseNormalizeCefr(feature.cefr) == level) feature.id,
  ];
  if (ids.isEmpty) return filter;
  final fullySelected = coursePracticeCefrFullySelected(
    filter,
    cefr: level,
    readArticles: readArticles,
  );
  final next = Set<int>.from(filter.excludedIds);
  if (fullySelected) {
    next.addAll(ids);
  } else {
    next.removeAll(ids);
  }
  return filter.copyWith(excludedIds: next);
}

/// Selects starred lessons only: every non-favorite read lesson is excluded.
CoursePracticeFilter coursePracticeFilterSelectFavorites(
  List<GrammarCatalogFeature> readArticles,
) {
  final hasFavorites = readArticles.any((feature) => feature.articleFavorite);
  if (!hasFavorites) return CoursePracticeFilter.empty;
  return CoursePracticeFilter(
    excludedIds: {
      for (final feature in readArticles)
        if (!feature.articleFavorite) feature.id,
    },
  );
}

CoursePracticeFilter coursePracticeFilterSelectAll() {
  return const CoursePracticeFilter();
}

CoursePracticeFilter coursePracticeFilterDeselectAll(
  List<GrammarCatalogFeature> readArticles,
) {
  return CoursePracticeFilter(
    excludedIds: {for (final feature in readArticles) feature.id},
  );
}
