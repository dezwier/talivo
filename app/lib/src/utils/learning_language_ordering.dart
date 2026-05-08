import 'package:archipelago/src/features/shared/domain/language.dart';

/// Sentinel item used to mark where a divider should be rendered between the
/// "learning languages" section and the rest.
class LearningLanguageDividerItem {
  const LearningLanguageDividerItem();
}

/// Either a [Language] or a [LearningLanguageDividerItem]. Consumers render
/// language items normally and draw a divider where the sentinel appears.
typedef LearningLanguageOrderedItem = Object;

/// Partition [languages] into the user's actively-learning languages and the
/// rest. Learning languages are those with a positive [activityCounts] entry
/// (i.e. at least one practiced `user_lemma_script` row); the user's currently
/// selected [pinnedLanguageCode] is always included in the learning group, even
/// when it has no activity yet.
///
/// Output ordering:
/// 1. Learning languages by activity count desc, then [displayName] asc.
/// 2. A [LearningLanguageDividerItem] (only when both sections are non-empty).
/// 3. Remaining languages, sorted by [displayName] asc.
List<LearningLanguageOrderedItem> buildLearningLanguageOrderedItems({
  required List<Language> languages,
  required Map<String, int> activityCounts,
  String? pinnedLanguageCode,
  required String Function(Language) displayName,
}) {
  final learning = <Language>[];
  final other = <Language>[];

  for (final lang in languages) {
    final count = activityCounts[lang.code] ?? 0;
    if (count > 0 || lang.code == pinnedLanguageCode) {
      learning.add(lang);
    } else {
      other.add(lang);
    }
  }

  learning.sort((a, b) {
    final ca = activityCounts[a.code] ?? 0;
    final cb = activityCounts[b.code] ?? 0;
    if (ca != cb) return cb.compareTo(ca);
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
