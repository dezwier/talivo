import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';

/// Sentinel item used to mark where a divider should be rendered between the
/// "learning languages" section and the rest.
class LearningLanguageDividerItem {
  const LearningLanguageDividerItem();
}

/// Either a [Language] or a [LearningLanguageDividerItem]. Consumers render
/// language items normally and draw a divider where the sentinel appears.
typedef LearningLanguageOrderedItem = Object;

/// Sort keys for learning-language lists (profile cards, pickers).
///
/// Descending priority: words learned, graduated, learning (lemma), made.
class LanguageLearningSortMetrics {
  final int wordsLearned;
  final int graduated;
  final int learning;
  final int made;

  const LanguageLearningSortMetrics({
    this.wordsLearned = 0,
    this.graduated = 0,
    this.learning = 0,
    this.made = 0,
  });

  static const zero = LanguageLearningSortMetrics();

  factory LanguageLearningSortMetrics.fromLanguageStat(LanguageStat stat) {
    return LanguageLearningSortMetrics(
      wordsLearned: stat.uniqueWordsCount,
      graduated: stat.graduatedCount,
      learning: stat.lemmaCount,
      made: stat.cardsMade,
    );
  }

  /// Fallback when only practiced-lemma activity counts are available.
  factory LanguageLearningSortMetrics.fromActivityCount(int activityCount) {
    return LanguageLearningSortMetrics(learning: activityCount);
  }

  bool get hasLearned => learning > 0;
}

/// Compare [a] vs [b] for descending sort (higher activity first).
int compareLanguageLearningSortMetrics(
  LanguageLearningSortMetrics a,
  LanguageLearningSortMetrics b,
) {
  int desc(int x, int y) => y.compareTo(x);

  var cmp = desc(a.wordsLearned, b.wordsLearned);
  if (cmp != 0) return cmp;
  cmp = desc(a.graduated, b.graduated);
  if (cmp != 0) return cmp;
  cmp = desc(a.learning, b.learning);
  if (cmp != 0) return cmp;
  return desc(a.made, b.made);
}

/// Build per-language sort metrics from summary stats, optionally merging
/// [activityCounts] (practiced `user_lemma_script` rows) for languages missing
/// from summary.
Map<String, LanguageLearningSortMetrics> sortMetricsFromLanguageStats(
  Iterable<LanguageStat> stats, {
  Map<String, int>? activityCounts,
}) {
  final map = <String, LanguageLearningSortMetrics>{
    for (final stat in stats)
      stat.languageCode: LanguageLearningSortMetrics.fromLanguageStat(stat),
  };
  if (activityCounts != null) {
    for (final entry in activityCounts.entries) {
      map.putIfAbsent(
        entry.key,
        () => LanguageLearningSortMetrics.fromActivityCount(entry.value),
      );
    }
  }
  return map;
}

/// Language codes for profile summary tiles where learned > 0, sorted by metrics.
List<String> orderedProfileLanguageCodes({
  required Map<String, LanguageLearningSortMetrics> sortMetrics,
}) {
  final list = sortMetrics.entries
      .where((entry) => entry.value.hasLearned)
      .map((entry) => entry.key)
      .toList();
  list.sort((a, b) {
    final cmp = compareLanguageLearningSortMetrics(
      sortMetrics[a] ?? LanguageLearningSortMetrics.zero,
      sortMetrics[b] ?? LanguageLearningSortMetrics.zero,
    );
    if (cmp != 0) return cmp;
    return a.compareTo(b);
  });
  return list;
}

/// Partition [languages] into those with learned > 0 (sorted by metrics desc) and
/// the rest (sorted by [displayName] asc).
List<LearningLanguageOrderedItem> buildLearningLanguageOrderedItems({
  required List<Language> languages,
  required Map<String, LanguageLearningSortMetrics> sortMetrics,
  required String Function(Language) displayName,
}) {
  final learning = <Language>[];
  final other = <Language>[];

  for (final lang in languages) {
    final hasLearned = sortMetrics[lang.code]?.hasLearned ?? false;
    if (hasLearned) {
      learning.add(lang);
    } else {
      other.add(lang);
    }
  }

  learning.sort((a, b) {
    final ma = sortMetrics[a.code] ?? LanguageLearningSortMetrics.zero;
    final mb = sortMetrics[b.code] ?? LanguageLearningSortMetrics.zero;
    final cmp = compareLanguageLearningSortMetrics(ma, mb);
    if (cmp != 0) return cmp;
    return displayName(a).compareTo(displayName(b));
  });

  other.sort((a, b) => displayName(a).compareTo(displayName(b)));

  return [
    ...learning,
    if (learning.isNotEmpty && other.isNotEmpty)
      const LearningLanguageDividerItem(),
    ...other,
  ];
}
