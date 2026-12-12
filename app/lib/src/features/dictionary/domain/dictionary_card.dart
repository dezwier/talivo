import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:archipelago/src/utils/text_utils.dart';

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
  final String? entryKind;
  final DictionaryCardLemmaWord? lemmaWord;
  final List<DictionaryCardGrammarTag> grammarTags;
  final List<DictionaryCardScriptText> scriptTexts;
  /// Populated from POST /dictionary when server has a cached breakdown for this lemma + native lang.
  final GrammarBreakdownResult? grammarBreakdown;

  DictionaryCard({
    required this.id,
    required this.conceptId,
    required this.languageCode,
    required this.translation,
    this.description,
    this.ipa,
    this.audioPath,
    this.notes,
    this.entryKind,
    this.lemmaWord,
    this.grammarTags = const [],
    this.scriptTexts = const [],
    this.grammarBreakdown,
  });

  /// Parses [script_texts]. When no row has non-empty [DictionaryCardScriptText.text]
  /// (common on lesson/workout lemmas), builds one row from lemma-level [script_name],
  /// [script_code], [learning_font_size], and [translation] so dictionary / discovery
  /// faces get the same scaling metadata as full dictionary payloads.
  static List<DictionaryCardScriptText> scriptTextsFromLemmaJson(
    Map<String, dynamic> json,
  ) {
    final parsed = (json['script_texts'] as List<dynamic>? ?? const [])
        .map((row) =>
            DictionaryCardScriptText.fromJson(row as Map<String, dynamic>))
        .toList();
    final hasRenderableText =
        parsed.any((row) => row.text.trim().isNotEmpty);
    if (hasRenderableText) return parsed;

    final lemmaName = (json['script_name'] as String?)?.trim();
    final lemmaCode = (json['script_code'] as String?)?.trim();
    final translation = (json['translation'] as String? ?? '').trim();
    final hasScriptMeta = (lemmaName != null && lemmaName.isNotEmpty) ||
        (lemmaCode != null && lemmaCode.isNotEmpty);
    if (translation.isNotEmpty && hasScriptMeta) {
      final rawLf = json['learning_font_size'];
      double? learningFontSize;
      if (rawLf is num) {
        learningFontSize = rawLf.toDouble();
      } else if (rawLf is String) {
        learningFontSize = double.tryParse(rawLf.trim());
      }
      return [
        DictionaryCardScriptText(
          scriptCode: lemmaCode ?? '',
          scriptName: lemmaName ?? '',
          scriptType: '',
          isDefault: true,
          learningOrder: 0,
          text: translation,
          learningFontSize: learningFontSize,
        ),
      ];
    }
    return parsed;
  }

  factory DictionaryCard.fromJson(Map<String, dynamic> json) {
    final gbRaw = json['grammar_breakdown'];
    return DictionaryCard(
      id: json['id'] as int,
      conceptId: json['concept_id'] as int,
      languageCode: json['language_code'] as String,
      translation: json['translation'] as String,
      description: normalizedDescriptionText(json['description'] as String?),
      ipa: json['ipa'] as String?,
      audioPath: json['audio_path'] as String?,
      notes: json['notes'] as String?,
      entryKind: (json['entry_kind'] as String?)?.trim().toLowerCase(),
      lemmaWord: DictionaryCardLemmaWord.fromJsonNullable(
        json['lemma_word'] as Map<String, dynamic>?,
      ),
      grammarTags: (json['grammar_tags'] as List<dynamic>? ?? const [])
          .map((tag) =>
              DictionaryCardGrammarTag.fromJson(tag as Map<String, dynamic>))
          .where((tag) => tag.title.isNotEmpty)
          .toList(),
      scriptTexts: scriptTextsFromLemmaJson(json),
      grammarBreakdown: gbRaw is Map<String, dynamic>
          ? GrammarBreakdownResult.fromJson(gbRaw)
          : null,
    );
  }
}

class DictionaryCardLemmaWord {
  final String? pos;
  final String? gender;
  final String? article;
  final String? exampleSentence;

  /// A second form this meaning needs: feminine | perfective | formal | vehicle.
  final String? variantKind;
  final String? variantText;

  DictionaryCardLemmaWord({
    this.pos,
    this.gender,
    this.article,
    this.exampleSentence,
    this.variantKind,
    this.variantText,
  });

  static DictionaryCardLemmaWord? fromJsonNullable(Map<String, dynamic>? json) {
    if (json == null) return null;
    final pos = (json['pos'] as String?)?.trim();
    final gender = (json['gender'] as String?)?.trim().toLowerCase();
    final article = (json['article'] as String?)?.trim();
    final exampleSentence = (json['example_sentence'] as String?)?.trim();
    final variantKind = (json['variant_kind'] as String?)?.trim().toLowerCase();
    final variantText = (json['variant_text'] as String?)?.trim();
    final hasVariant = variantKind != null &&
        variantKind.isNotEmpty &&
        variantText != null &&
        variantText.isNotEmpty;
    return DictionaryCardLemmaWord(
      pos: (pos == null || pos.isEmpty) ? null : pos,
      gender: (gender == null || gender.isEmpty) ? null : gender,
      article: (article == null || article.isEmpty) ? null : article,
      exampleSentence: (exampleSentence == null || exampleSentence.isEmpty)
          ? null
          : exampleSentence,
      variantKind: hasVariant ? variantKind : null,
      variantText: hasVariant ? variantText : null,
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
  /// From API `script.show_in_app`; false for auxiliary scripts like hiragana (TTS only).
  final bool showInApp;
  /// From API `script.learning_font_size`; null falls back to cached language scripts / 1.0.
  final double? learningFontSize;

  DictionaryCardScriptText({
    required this.scriptCode,
    required this.scriptName,
    required this.scriptType,
    required this.isDefault,
    required this.learningOrder,
    required this.text,
    this.showInApp = true,
    this.learningFontSize,
  });

  factory DictionaryCardScriptText.fromJson(Map<String, dynamic> json) {
    final rawLf = json['learning_font_size'];
    double? learningFontSize;
    if (rawLf is num) {
      learningFontSize = rawLf.toDouble();
    } else if (rawLf is String) {
      learningFontSize = double.tryParse(rawLf.trim());
    }
    return DictionaryCardScriptText(
      scriptCode: (json['script_code'] as String? ?? '').trim().toLowerCase(),
      scriptName: (json['script_name'] as String? ?? '').trim(),
      scriptType: (json['script_type'] as String? ?? '').trim(),
      isDefault: json['is_default'] == true,
      learningOrder: (json['learning_order'] as num?)?.toInt() ?? 1,
      text: (json['text'] as String? ?? '').trim(),
      showInApp: json['show_in_app'] != false,
      learningFontSize: learningFontSize,
    );
  }
}
