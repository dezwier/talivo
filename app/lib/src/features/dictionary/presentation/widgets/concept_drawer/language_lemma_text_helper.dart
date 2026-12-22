import 'dart:ui' show Locale;

import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/lemma_pos_names.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/app_language_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';
import 'package:archipelago/src/utils/ipa_utils.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/text_utils.dart';

/// The part of speech in the lemma's own language, whichever side it is on:
/// from the app's translations, else [lemmaPosNameIn], else in English. The
/// API's canonical English value stays the one for logic.
String _posLabel(String pos, String languageCode) {
  final code = languageCode.trim().toLowerCase();
  final locale = _localeOfLemmaLanguage(code);
  if (locale != null) return _translatedPos(pos, lookupAppLocalizations(locale));
  return lemmaPosNameIn(code, pos) ??
      _translatedPos(pos, lookupAppLocalizations(const Locale('en')));
}

String _translatedPos(String pos, AppLocalizations l10n) => switch (pos) {
      'noun' => l10n.lemmaPosNoun,
      'proper noun' => l10n.lemmaPosProperNoun,
      'pronoun' => l10n.lemmaPosPronoun,
      'verb' => l10n.lemmaPosVerb,
      'adjective' => l10n.lemmaPosAdjective,
      'adverb' => l10n.lemmaPosAdverb,
      'adposition' => l10n.lemmaPosAdposition,
      'preposition' => l10n.lemmaPosPreposition,
      'postposition' => l10n.lemmaPosPostposition,
      'determiner' => l10n.lemmaPosDeterminer,
      'article' => l10n.lemmaPosArticle,
      'numeral' => l10n.lemmaPosNumeral,
      'conjunction' => l10n.lemmaPosConjunction,
      'coordinating conjunction' => l10n.lemmaPosCoordinatingConjunction,
      'subordinating conjunction' => l10n.lemmaPosSubordinatingConjunction,
      'particle' => l10n.lemmaPosParticle,
      'interjection' => l10n.lemmaPosInterjection,
      'auxiliary' => l10n.lemmaPosAuxiliary,
      'modal verb' => l10n.lemmaPosModalVerb,
      'classifier' => l10n.lemmaPosClassifier,
      'other' => l10n.lemmaPosOther,
      _ => pos,
    };

/// One-line metadata for a word lemma (gender / article / part-of-speech / details).
///
/// Returned in display order using the same vocabulary as the rendered card.
/// Returns null when nothing displayable was assembled.
String? dictionaryCardWordMetadataLine(
  DictionaryCardLemmaWord? lemmaWord, {
  required String languageCode,
  required bool showGender,
  required bool showArticle,
}) {
  if (lemmaWord == null) return null;
  final metaSegments = <String>[];
  if (showGender) {
    final gender = lemmaWord.gender?.trim().toLowerCase();
    final genderAbbrev = switch (gender) {
      'masculine' => 'm.',
      'feminine' => 'f.',
      'neuter' => 'n.',
      'common' => 'c.',
      'uter' => 'u.',
      'animate' => 'anim.',
      'inanimate' => 'inan.',
      'personal' => 'pers.',
      'impersonal' => 'impers.',
      'virile' => 'vir.',
      'nonvirile' => 'nonvir.',
      'human' => 'hum.',
      'nonhuman' => 'nonhum.',
      'other' => 'oth.',
      _ => null,
    };
    if (genderAbbrev != null) {
      metaSegments.add(genderAbbrev);
    }
  }
  if (showArticle) {
    final article = lemmaWord.article?.trim();
    if (article != null && article.isNotEmpty) {
      metaSegments.add(article);
    }
  }
  final pos = lemmaWord.pos?.trim();
  if (pos != null && pos.isNotEmpty) {
    metaSegments.add(_posLabel(pos, languageCode));
  }
  if (lemmaWord.details.isNotEmpty) {
    metaSegments.add(lemmaWord.details.join(', '));
  }
  if (metaSegments.isEmpty) return null;
  return metaSegments.join(' · ');
}

/// The label of a word lemma's second form ("female", "by vehicle"), or null for an unknown kind.
String? dictionaryCardVariantLabel(String kind, AppLocalizations l10n) {
  return switch (kind) {
    'feminine' => l10n.lemmaVariantFeminine,
    'perfective' => l10n.lemmaVariantPerfective,
    'formal' => l10n.lemmaVariantFormal,
    'vehicle' => l10n.lemmaVariantVehicle,
    _ => null,
  };
}

final _cardLocales = {
  for (final locale in AppLocalizations.supportedLocales)
    locale.toString(): locale,
};
final _cardLocaleCodes = _cardLocales.keys.toList(growable: false);

/// The app translation in a lemma's language, or null when there is none.
Locale? _localeOfLemmaLanguage(String code) =>
    _cardLocales[AppLanguageProvider.uiLanguageOf(code, _cardLocaleCodes)];

/// Variant labels on the immersion face use the lemma language. Where there
/// is no matching translation, show the related form without a foreign label.
String? dictionaryCardVariantLine(DictionaryCard card) {
  if (card.variantInBreakdown) return null;
  final kind = card.lemmaWord?.variantKind;
  final text = card.lemmaWord?.variantText;
  if (kind == null || text == null) return null;
  final locale = _localeOfLemmaLanguage(card.languageCode.toLowerCase());
  if (locale == null) return '→ $text';
  final label = dictionaryCardVariantLabel(kind, lookupAppLocalizations(locale));
  return label == null ? null : '$label: $text';
}

/// Gender/article visibility for a lemma language (matches dictionary card faces).
({bool showGender, bool showArticle}) dictionaryLemmaGrammarVisibilityForLanguage(
  String languageCode,
  List<Language> languages,
) {
  final norm = languageCode.trim().toLowerCase();
  final showGender = languages
      .where((l) => l.hasGender)
      .map((l) => l.code.trim().toLowerCase())
      .contains(norm);
  final showArticle = languages
      .where((l) => l.hasMultipleArticles)
      .map((l) => l.code.trim().toLowerCase())
      .contains(norm);
  return (showGender: showGender, showArticle: showArticle);
}

/// Combined IPA + word-metadata line for lesson/workout lemma JSON (dictionary title row).
String? lemmaJsonIpaAndWordMetadataLine(
  Map<String, dynamic> lemma, {
  required bool showGender,
  required bool showArticle,
}) {
  final entryKind = entryKindFromLemmaJson(lemma)?.trim().toLowerCase();
  final wordMeta = entryKind == 'word'
      ? dictionaryCardWordMetadataLine(
          DictionaryCardLemmaWord.fromJsonNullable(
            lemma['lemma_word'] as Map<String, dynamic>?,
          ),
          languageCode: lemma['language_code'] as String? ?? '',
          showGender: showGender,
          showArticle: showArticle,
        )
      : null;
  final hasIpa = normalizeIpa(lemma['ipa'] as String?).isNotEmpty;
  final hasWordMeta = wordMeta != null && wordMeta.isNotEmpty;
  if (!hasIpa && !hasWordMeta) return null;
  return [
    if (hasIpa) formatIpaForDisplay(lemma['ipa'] as String?),
    if (hasWordMeta) wordMeta,
  ].join(' · ');
}

/// Sentence-case the first cased letter for learner-facing descriptions/definitions.
///
/// A word that starts with a digit stays as written: in a romanization such as
/// Arabizi the digit is a letter ("3eesh", not "3Eesh").
String dictionaryLemmaSentenceCase(String value) {
  final trimmed = value.trim();
  if (trimmed.isNotEmpty && RegExp(r'^[0-9]').hasMatch(trimmed)) return trimmed;
  return ensureDescriptionCapitalized(value);
}

/// Ordered script rows for a card, matching `LanguageLemmaWidget` / primary title logic.
List<DictionaryCardScriptText> dictionaryCardResolvedScriptTextRows({
  required DictionaryCard card,
  required String languageCode,
  bool suppressScriptTexts = false,
  bool showOnlyDefaultScript = false,
  String? targetLanguageCodeForScriptFilter,
  List<String>? enabledLearningScriptCodes,
}) {
  final tFilter = targetLanguageCodeForScriptFilter?.trim().toLowerCase();
  final langNorm = languageCode.trim().toLowerCase();
  final applyScriptFilter = tFilter != null &&
      tFilter.isNotEmpty &&
      langNorm == tFilter &&
      enabledLearningScriptCodes != null;
  var scriptTexts = suppressScriptTexts
      ? <DictionaryCardScriptText>[]
      : card.scriptTexts.where((row) => row.text.trim().isNotEmpty).toList()
    ..sort((a, b) {
      if (a.isDefault != b.isDefault) {
        return a.isDefault ? -1 : 1;
      }
      return a.learningOrder.compareTo(b.learningOrder);
    });
  if (applyScriptFilter) {
    final allow = enabledLearningScriptCodes
        .map((c) => c.trim().toLowerCase())
        .where((c) => c.isNotEmpty)
        .toSet();
    scriptTexts = scriptTexts
        .where((row) => allow.contains(row.scriptCode.trim().toLowerCase()))
        .toList();
  }
  if (showOnlyDefaultScript && scriptTexts.length > 1) {
    scriptTexts = scriptTexts.take(1).toList();
  }
  return scriptTexts;
}

/// Primary visible lemma string (default script line or [DictionaryCard.translation]),
/// matching `LanguageLemmaWidget` title logic.
String dictionaryCardPrimaryTitleText({
  required DictionaryCard card,
  required String languageCode,
  bool suppressScriptTexts = false,
  bool showOnlyDefaultScript = false,
  String? targetLanguageCodeForScriptFilter,
  List<String>? enabledLearningScriptCodes,
}) {
  final titleText = HtmlEntityDecoder.decode(card.translation);
  final scriptTexts = dictionaryCardResolvedScriptTextRows(
    card: card,
    languageCode: languageCode,
    suppressScriptTexts: suppressScriptTexts,
    showOnlyDefaultScript: showOnlyDefaultScript,
    targetLanguageCodeForScriptFilter: targetLanguageCodeForScriptFilter,
    enabledLearningScriptCodes: enabledLearningScriptCodes,
  );
  if (scriptTexts.isNotEmpty) {
    return HtmlEntityDecoder.decode(scriptTexts.first.text.trim());
  }
  return titleText;
}

/// DB script metadata for the primary visible line (first resolved script row).
({String? scriptName, String? scriptCode, double? learningFontSize})
    dictionaryCardPrimaryScriptMeta({
  required DictionaryCard card,
  required String languageCode,
  bool suppressScriptTexts = false,
  bool showOnlyDefaultScript = false,
  String? targetLanguageCodeForScriptFilter,
  List<String>? enabledLearningScriptCodes,
}) {
  final scriptTexts = dictionaryCardResolvedScriptTextRows(
    card: card,
    languageCode: languageCode,
    suppressScriptTexts: suppressScriptTexts,
    showOnlyDefaultScript: showOnlyDefaultScript,
    targetLanguageCodeForScriptFilter: targetLanguageCodeForScriptFilter,
    enabledLearningScriptCodes: enabledLearningScriptCodes,
  );
  if (scriptTexts.isEmpty) {
    return (scriptName: null, scriptCode: null, learningFontSize: null);
  }
  final r = scriptTexts.first;
  return (
    scriptName: r.scriptName,
    scriptCode: r.scriptCode,
    learningFontSize: r.learningFontSize,
  );
}
