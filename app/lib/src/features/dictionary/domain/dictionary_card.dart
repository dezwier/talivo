class DictionaryCardGrammarTag {
  final int grammarCatalogId;
  final String title;
  final double confidenceScore;
  final bool isPrimary;
  final String? cefr;

  DictionaryCardGrammarTag({
    required this.grammarCatalogId,
    required this.title,
    required this.confidenceScore,
    this.isPrimary = false,
    this.cefr,
  });

  factory DictionaryCardGrammarTag.fromJson(Map<String, dynamic> json) {
    final rawConfidence = json['confidence_score'];
    final confidence = rawConfidence is num ? rawConfidence.toDouble() : 0.0;
    final rawPrimary = json['is_primary'];
    final primary = rawPrimary is bool
        ? rawPrimary
        : rawPrimary?.toString().toLowerCase() == 'true';
    final rawCefr = json['cefr'];
    final cefrStr = rawCefr is String ? rawCefr.trim() : null;
    return DictionaryCardGrammarTag(
      grammarCatalogId: json['grammar_catalog_id'] as int,
      title: (json['title'] as String? ?? '').trim(),
      confidenceScore: confidence,
      isPrimary: primary,
      cefr: (cefrStr == null || cefrStr.isEmpty) ? null : cefrStr,
    );
  }
}

/// Primary tag first, then other tags by confidence (highest first).
List<DictionaryCardGrammarTag> grammarTagsSortedForDisplay(
  List<DictionaryCardGrammarTag> tags,
) {
  final sorted = List<DictionaryCardGrammarTag>.from(tags);
  sorted.sort((a, b) {
    if (a.isPrimary != b.isPrimary) {
      return a.isPrimary ? -1 : 1;
    }
    return b.confidenceScore.compareTo(a.confidenceScore);
  });
  return sorted;
}

class DictionaryCard {
  final int id;
  final int conceptId;
  final String languageCode;
  final String translation;
  final String? description;
  final String? ipa;
  final String? audioPath;
  final String? notes;
  final List<DictionaryCardGrammarTag> grammarTags;
  final List<DictionaryCardScriptText> scriptTexts;

  DictionaryCard({
    required this.id,
    required this.conceptId,
    required this.languageCode,
    required this.translation,
    this.description,
    this.ipa,
    this.audioPath,
    this.notes,
    this.grammarTags = const [],
    this.scriptTexts = const [],
  });

  factory DictionaryCard.fromJson(Map<String, dynamic> json) {
    return DictionaryCard(
      id: json['id'] as int,
      conceptId: json['concept_id'] as int,
      languageCode: json['language_code'] as String,
      translation: json['translation'] as String,
      description: json['description'] as String?,
      ipa: json['ipa'] as String?,
      audioPath: json['audio_path'] as String?,
      notes: json['notes'] as String?,
      grammarTags: (json['grammar_tags'] as List<dynamic>? ?? const [])
          .map((tag) =>
              DictionaryCardGrammarTag.fromJson(tag as Map<String, dynamic>))
          .where((tag) => tag.title.isNotEmpty)
          .toList(),
      scriptTexts: (json['script_texts'] as List<dynamic>? ?? const [])
          .map((row) =>
              DictionaryCardScriptText.fromJson(row as Map<String, dynamic>))
          .toList(),
    );
  }
}

class DictionaryCardScriptText {
  final String scriptCode;
  final String scriptName;
  final String scriptType;
  final bool isDefault;
  final int learningOrder;
  final String text;

  DictionaryCardScriptText({
    required this.scriptCode,
    required this.scriptName,
    required this.scriptType,
    required this.isDefault,
    required this.learningOrder,
    required this.text,
  });

  factory DictionaryCardScriptText.fromJson(Map<String, dynamic> json) {
    return DictionaryCardScriptText(
      scriptCode: (json['script_code'] as String? ?? '').trim().toLowerCase(),
      scriptName: (json['script_name'] as String? ?? '').trim(),
      scriptType: (json['script_type'] as String? ?? '').trim(),
      isDefault: json['is_default'] == true,
      learningOrder: (json['learning_order'] as num?)?.toInt() ?? 1,
      text: (json['text'] as String? ?? '').trim(),
    );
  }
}
