import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';

/// Per-user filter for which read articles hub practice samples from.
class CoursePracticeFilter {
  const CoursePracticeFilter({
    this.selectedCefrs = const {},
    this.favoritesOnly = false,
    this.excludedIds = const {},
  });

  static const empty = CoursePracticeFilter();

  /// Empty or a set that covers every currently-read CEFR means no CEFR cut.
  final Set<String> selectedCefrs;
  final bool favoritesOnly;

  /// Read-article catalog ids the user unchecked. New reads stay included.
  final Set<int> excludedIds;

  CoursePracticeFilter copyWith({
    Set<String>? selectedCefrs,
    bool? favoritesOnly,
    Set<int>? excludedIds,
  }) {
    return CoursePracticeFilter(
      selectedCefrs: selectedCefrs ?? this.selectedCefrs,
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
      excludedIds: excludedIds ?? this.excludedIds,
    );
  }

  Map<String, dynamic> toJson() {
    final cefr = selectedCefrs.toList()..sort();
    final ids = excludedIds.toList()..sort();
    return {
      'cefr': cefr,
      'favorites_only': favoritesOnly,
      'excluded_ids': ids,
    };
  }

  factory CoursePracticeFilter.fromJson(Map<String, dynamic>? json) {
    if (json == null) return empty;
    final cefrs = <String>{};
    final cefrRaw = json['cefr'];
    if (cefrRaw is List) {
      for (final item in cefrRaw) {
        final value = courseNormalizeCefr('$item');
        if (kCourseCefrOrder.contains(value)) cefrs.add(value);
      }
    }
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
    return CoursePracticeFilter(
      selectedCefrs: cefrs,
      favoritesOnly: json['favorites_only'] == true,
      excludedIds: excluded,
    );
  }

  @override
  bool operator ==(Object other) {
    if (other is! CoursePracticeFilter) return false;
    return favoritesOnly == other.favoritesOnly &&
        _sameStrings(selectedCefrs, other.selectedCefrs) &&
        _sameInts(excludedIds, other.excludedIds);
  }

  @override
  int get hashCode => Object.hash(
        favoritesOnly,
        Object.hashAll(selectedCefrs.toList()..sort()),
        Object.hashAll(excludedIds.toList()..sort()),
      );
}

bool _sameStrings(Set<String> a, Set<String> b) {
  if (a.length != b.length) return false;
  return a.containsAll(b);
}

bool _sameInts(Set<int> a, Set<int> b) {
  if (a.length != b.length) return false;
  return a.containsAll(b);
}

Set<String> coursePracticeReadCefrs(List<GrammarCatalogFeature> articles) {
  return {
    for (final feature in articles)
      if (feature.articleRead) courseNormalizeCefr(feature.cefr),
  }..removeWhere((cefr) => cefr.isEmpty);
}

List<GrammarCatalogFeature> coursePracticeReadArticles(
  List<GrammarCatalogFeature> articles,
) {
  return [
    for (final feature in articles)
      if (feature.articleRead) feature
  ];
}

bool coursePracticeCefrRestricts(
  CoursePracticeFilter filter,
  Set<String> readCefrs,
) {
  if (filter.selectedCefrs.isEmpty || readCefrs.isEmpty) return false;
  return !readCefrs.every(filter.selectedCefrs.contains);
}

/// Articles shown in the filter sheet (excluded rows stay visible so they can
/// be re-checked). CEFR and favorites-only hide rows.
List<GrammarCatalogFeature> coursePracticeFilterVisibleArticles(
  CoursePracticeFilter filter,
  List<GrammarCatalogFeature> readArticles,
) {
  var pool = List<GrammarCatalogFeature>.from(readArticles);
  final readCefrs = {
    for (final feature in pool) courseNormalizeCefr(feature.cefr),
  }..removeWhere((cefr) => cefr.isEmpty);
  if (coursePracticeCefrRestricts(filter, readCefrs)) {
    pool = [
      for (final feature in pool)
        if (filter.selectedCefrs.contains(courseNormalizeCefr(feature.cefr)))
          feature,
    ];
  }
  if (filter.favoritesOnly) {
    pool = [
      for (final feature in pool)
        if (feature.articleFavorite) feature,
    ];
  }
  return pool;
}

/// Articles hub practice should sample from.
List<GrammarCatalogFeature> resolveCoursePracticeArticles(
  CoursePracticeFilter filter,
  List<GrammarCatalogFeature> articles,
) {
  final visible = coursePracticeFilterVisibleArticles(
    filter,
    coursePracticeReadArticles(articles),
  );
  return [
    for (final feature in visible)
      if (!filter.excludedIds.contains(feature.id)) feature,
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

bool coursePracticeFilterIsModified(
  CoursePracticeFilter filter, {
  required List<GrammarCatalogFeature> readArticles,
}) {
  if (filter.favoritesOnly) return true;
  final readIds = {for (final feature in readArticles) feature.id};
  if (filter.excludedIds.any(readIds.contains)) return true;
  final readCefrs = {
    for (final feature in readArticles) courseNormalizeCefr(feature.cefr),
  }..removeWhere((cefr) => cefr.isEmpty);
  return coursePracticeCefrRestricts(filter, readCefrs);
}

CoursePracticeFilter coursePracticeFilterToggleCefr({
  required CoursePracticeFilter filter,
  required String cefr,
  required Set<String> readCefrs,
}) {
  final level = courseNormalizeCefr(cefr);
  if (!readCefrs.contains(level)) return filter;
  final selected = Set<String>.from(
    filter.selectedCefrs.isEmpty ? readCefrs : filter.selectedCefrs,
  );
  if (selected.contains(level)) {
    selected.remove(level);
  } else {
    selected.add(level);
  }
  final normalized = readCefrs.isNotEmpty && readCefrs.every(selected.contains)
      ? <String>{}
      : selected;
  return filter.copyWith(selectedCefrs: normalized);
}

CoursePracticeFilter coursePracticeFilterToggleFavorite({
  required CoursePracticeFilter filter,
  required bool favoritesOnly,
}) {
  if (favoritesOnly) {
    return filter.copyWith(favoritesOnly: true, excludedIds: const {});
  }
  return filter.copyWith(favoritesOnly: false);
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
