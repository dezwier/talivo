import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item_fading_tags_row.dart';

/// Renders the grammar-tag chip row for a [LanguageLemmaWidget] / dictionary
/// card face. Sorts tags by display order (see
/// [grammarTagsSortedForDisplay]) and wires the badge styling helpers used by
/// [DictionaryItemFadingTagsRow].
class LanguageLemmaGrammarTags extends StatelessWidget {
  final List<DictionaryCardGrammarTag> grammarTags;
  final String learningLanguageCode;

  const LanguageLemmaGrammarTags({
    super.key,
    required this.grammarTags,
    required this.learningLanguageCode,
  });

  static double _badgeOpacityFromConfidence(double confidenceScore) {
    final clamped = confidenceScore.clamp(0.0, 1.0);
    return 0.12 + (clamped * 0.06);
  }

  static String _badgeTitleWithEllipsis(String title) {
    final trimmed = title.trim();
    if (trimmed.length <= 50) return trimmed;
    return '${trimmed.substring(0, 50)}...';
  }

  @override
  Widget build(BuildContext context) {
    final sortedTags = grammarTagsSortedForDisplay(grammarTags);
    return DictionaryItemFadingTagsRow(
      sortedTags: sortedTags,
      learningLanguageCode: learningLanguageCode,
      badgeOpacityFromConfidence: _badgeOpacityFromConfidence,
      badgeTitleWithEllipsis: _badgeTitleWithEllipsis,
    );
  }
}
