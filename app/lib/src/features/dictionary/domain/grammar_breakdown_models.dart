
/// One bullet: for phrases/sentences, [wordGroup] is a lemma-language chunk; for word lemmas,
/// [wordGroup] holds the native-language feature label (API key `feature`).
class GrammarBreakdownItem {
  const GrammarBreakdownItem({
    required this.wordGroup,
    required this.explanation,
  });

  /// Left column: lemma-language chunk, or native-language feature title for word entries.
  final String wordGroup;
  final String explanation;

  factory GrammarBreakdownItem.fromJson(Map<String, dynamic> json) {
    final feature = (json['feature'] as String? ?? '').trim();
    final wg = (json['word_group'] as String? ?? '').trim();
    return GrammarBreakdownItem(
      wordGroup: feature.isNotEmpty ? feature : wg,
      explanation: (json['explanation'] as String? ?? '').trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        if (wordGroup.isNotEmpty) 'word_group': wordGroup,
        'explanation': explanation,
      };
}

/// Result of a language-feature breakdown request (breakdown list + optional native translation).
/// Result of a language-feature breakdown request (breakdown list + optional native translation).
class GrammarBreakdownResult {
  const GrammarBreakdownResult({
    required this.breakdown,
    this.nativeTranslation,
    this.phraseLanguageCode,
  });

  final List<GrammarBreakdownItem> breakdown;
  final String? nativeTranslation;
  final String? phraseLanguageCode;

  factory GrammarBreakdownResult.fromJson(Map<String, dynamic> json) {
    final breakdown = json['breakdown'] as List<dynamic>?;
    final items = breakdown != null
        ? breakdown
            .map((e) => GrammarBreakdownItem.fromJson(e as Map<String, dynamic>))
            .toList()
        : <GrammarBreakdownItem>[];
    final nativeTranslation = json['native_translation'] as String?;
    final phraseLanguageCode = json['phrase_language_code'] as String?;
    return GrammarBreakdownResult(
      breakdown: items,
      nativeTranslation: nativeTranslation?.trim().isEmpty == true
          ? null
          : nativeTranslation?.trim(),
      phraseLanguageCode: phraseLanguageCode?.trim().isEmpty == true
          ? null
          : phraseLanguageCode?.trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'breakdown': breakdown.map((e) => e.toJson()).toList(),
        if (nativeTranslation != null) 'native_translation': nativeTranslation,
        if (phraseLanguageCode != null) 'phrase_language_code': phraseLanguageCode,
      };
}

/// Service for fetching language-feature breakdown of lemmas (word groups + explanations).
