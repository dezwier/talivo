part of 'edit_concept_screen.dart';

/// Result of saving the edit dialog. [phraseChanged] is true when the concept term was changed.
class ManualLemmaUpdate {
  final String languageCode;
  final String phrase;
  final int? cardId;
  final List<Map<String, String>> scriptTexts;

  const ManualLemmaUpdate({
    required this.languageCode,
    required this.phrase,
    required this.cardId,
    this.scriptTexts = const [],
  });

  ManualLemmaUpdate copyWith({int? cardId}) {
    return ManualLemmaUpdate(
      languageCode: languageCode,
      phrase: phrase,
      cardId: cardId ?? this.cardId,
      scriptTexts: scriptTexts,
    );
  }
}

class EditResult {
  final bool success;
  final bool phraseChanged;
  final bool hadLemmaMutations;
  final bool imageUpdated;
  final List<String> autoGenerateLanguages;
  final List<ManualLemmaUpdate> manualLemmaUpdates;
  final String updatedTerm;
  final String? updatedDescription;
  final String? updatedAttribution;
  final String closeMessage;

  const EditResult({
    required this.success,
    required this.phraseChanged,
    required this.hadLemmaMutations,
    this.imageUpdated = false,
    this.autoGenerateLanguages = const [],
    this.manualLemmaUpdates = const [],
    this.updatedTerm = '',
    this.updatedDescription,
    this.updatedAttribution,
    this.closeMessage = '',
  });
}

/// Persists manual lemma phrase/script edits before the edit drawer reports success.
/// Returns updates with resolved [cardId]s for any newly created lemmas.
Future<List<ManualLemmaUpdate>> persistManualLemmaUpdates({
  required int conceptId,
  required List<ManualLemmaUpdate> manualLemmaUpdates,
  String? authToken,
}) async {
  final persisted = <ManualLemmaUpdate>[];
  for (final manual in manualLemmaUpdates) {
    int lemmaId = manual.cardId ?? 0;
    if (lemmaId == 0) {
      final created = await DictionaryService.instance.createCard(
        conceptId: conceptId,
        languageCode: manual.languageCode,
        translation: manual.phrase,
        scriptTexts: manual.scriptTexts,
        authToken: authToken,
      );
      lemmaId = (created['id'] as int?) ?? 0;
    } else {
      await DictionaryService.instance.updateCard(
        cardId: lemmaId,
        translation: manual.phrase,
        scriptTexts: manual.scriptTexts,
        authToken: authToken,
      );
    }
    if (lemmaId == 0) {
      throw Exception('Failed to save lemma for ${manual.languageCode}');
    }
    persisted.add(manual.copyWith(cardId: lemmaId));
  }
  return persisted;
}

Future<void> runEditGenerationInBackground({
  required EditResult result,
  required int conceptId,
  required int? userId,
  String? authToken,
}) async {
  if (!result.hadLemmaMutations) return;
  for (final languageCode in result.autoGenerateLanguages) {
      final generateResult = await LemmaService.generateLemma(
        term: result.updatedTerm,
        targetLanguage: languageCode,
        description: result.updatedDescription,
        attribution: result.updatedAttribution,
        conceptId: conceptId,
        authToken: authToken,
      );
      if (generateResult['success'] != true) continue;
      final generationData = generateResult['data'] as Map<String, dynamic>?;
      final lemmaId = await _resolveBackgroundLemmaId(
        conceptId: conceptId,
        userId: userId,
        languageCode: languageCode,
        fallbackCardId: null,
        generationData: generationData,
      );
      if (lemmaId == null) continue;
      await GrammarBreakdownService.invalidateForLemma(lemmaId: lemmaId);
      final lemmaTerm = await _resolveBackgroundLemmaTranslation(
        conceptId: conceptId,
        userId: userId,
        languageCode: languageCode,
        lemmaId: lemmaId,
        generationData: generationData,
      );
      try {
        await LemmaAudioService.regenerateAudio(
          lemmaId: lemmaId,
          term: lemmaTerm,
          languageCode: languageCode,
          authToken: authToken,
        );
      } catch (_) {
        // Background regen — skip this lemma if TTS gen fails, keep the loop.
      }
    }

    for (final manual in result.manualLemmaUpdates) {
      int lemmaId = manual.cardId ?? 0;
      String? generatedDescription;
      String? generatedIpa;

      // Phrase/scripts should already be persisted in [persistManualLemmaUpdates]
      // before success; resolve id if missing, then refresh IPA/description/audio.
      if (lemmaId == 0) {
        final resolved = await _resolveBackgroundLemmaId(
          conceptId: conceptId,
          userId: userId,
          languageCode: manual.languageCode,
          fallbackCardId: null,
        );
        if (resolved != null) lemmaId = resolved;
      }
      if (lemmaId == 0) continue;
      await GrammarBreakdownService.invalidateForLemma(lemmaId: lemmaId);

      final ipaResult = await LemmaService.generateIpaFromPhrase(
        phrase: manual.phrase,
        targetLanguage: manual.languageCode,
        authToken: authToken,
      );
      if (ipaResult['success'] == true) {
        generatedIpa =
            (ipaResult['data'] as Map<String, dynamic>?)?['ipa'] as String?;
      }

      final descriptionResult =
          await LemmaService.generateDescriptionFromPhrase(
        phrase: manual.phrase,
        targetLanguage: manual.languageCode,
        authToken: authToken,
      );
      if (descriptionResult['success'] == true) {
        generatedDescription = (descriptionResult['data']
            as Map<String, dynamic>?)?['description'] as String?;
      }

      if ((generatedIpa != null && generatedIpa.isNotEmpty) ||
          (generatedDescription != null && generatedDescription.isNotEmpty)) {
        await DictionaryService.instance.updateCard(
          cardId: lemmaId,
          ipa: generatedIpa,
          description: generatedDescription,
          authToken: authToken,
        );
      }

      try {
        await LemmaAudioService.regenerateAudio(
          lemmaId: lemmaId,
          term: manual.phrase,
          description: generatedDescription,
          languageCode: manual.languageCode,
          authToken: authToken,
        );
      } catch (_) {
        // Background regen — skip this lemma if TTS gen fails, keep the loop.
      }
    }
}

Future<int?> _resolveBackgroundLemmaId({
  required int conceptId,
  required int? userId,
  required String languageCode,
  required int? fallbackCardId,
  Map<String, dynamic>? generationData,
}) async {
  final generatedId =
      generationData?['id'] as int? ?? generationData?['lemma_id'] as int?;
  if (generatedId != null && generatedId > 0) return generatedId;
  if (fallbackCardId != null && fallbackCardId > 0) return fallbackCardId;
  final lemmas = await DictionaryService.instance.getLemmasOnly(
    conceptId,
    [languageCode.toLowerCase()],
    userId: userId,
    nativeLanguageCode: null,
  );
  if (lemmas.isEmpty) return null;
  return (lemmas.first as Map<String, dynamic>)['id'] as int?;
}

Future<String?> _resolveBackgroundLemmaTranslation({
  required int conceptId,
  required int? userId,
  required String languageCode,
  required int lemmaId,
  Map<String, dynamic>? generationData,
}) async {
  final generatedTranslation = generationData?['translation'] as String?;
  if (generatedTranslation != null && generatedTranslation.trim().isNotEmpty) {
    return generatedTranslation.trim();
  }
  final lemmas = await DictionaryService.instance.getLemmasOnly(
    conceptId,
    [languageCode.toLowerCase()],
    userId: userId,
    nativeLanguageCode: null,
  );
  if (lemmas.isEmpty) return null;
  Map<String, dynamic>? matched;
  for (final lemma in lemmas) {
    final map = lemma as Map<String, dynamic>;
    if (map['id'] == lemmaId) {
      matched = map;
      break;
    }
  }
  final resolved = (matched ??
      lemmas.first as Map<String, dynamic>)['translation'] as String?;
  if (resolved == null || resolved.trim().isEmpty) return null;
  return resolved.trim();
}
