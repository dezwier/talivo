import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart'
    show DictionaryController;
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_manager.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/card_generation_state.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'dart:math';

import 'package:archipelago/src/features/create/data/card_generation_background_service.dart';
import 'package:archipelago/src/features/create/data/concept_service.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:provider/provider.dart';

/// Helper class for generate lemmas functionality in DictionaryScreen
class DictionaryScreenGenerateLemmaHelper {
  final DictionaryController controller;
  final LanguageVisibilityManager languageVisibilityManager;
  final CardGenerationState cardGenerationState;
  final bool Function() getIsLoadingConcepts;
  final Function(bool) setIsLoadingConcepts;
  final BuildContext context;
  final bool Function() mounted;
  final VoidCallback setState;
  final VoidCallback onCardGenerationComplete;

  DictionaryScreenGenerateLemmaHelper({
    required this.controller,
    required this.languageVisibilityManager,
    required this.cardGenerationState,
    required this.getIsLoadingConcepts,
    required this.setIsLoadingConcepts,
    required this.context,
    required this.mounted,
    required this.setState,
    required this.onCardGenerationComplete,
  });

  /// Fetches filtered concepts and returns those that need lemma generation (card-level).
  /// Returns a map with conceptIds, conceptTerms, conceptMissingLanguages, or null on error/empty.
  Future<Map<String, dynamic>?> fetchConceptsToGenerate() async {
    final visibleLanguages = controller.visibleLanguageCodes;
    if (visibleLanguages.isEmpty) return null;

    final List<PairedDictionaryItem> allFilteredItems = [];
    int currentPage = 1;
    bool hasMorePages = true;
    final effectiveTopicIds = controller.getEffectiveTopicIds();

    while (hasMorePages) {
      final result = await DictionaryService.instance.getDictionary(
        userId: controller.currentUser?.id,
        page: currentPage,
        pageSize: 100,
        sortBy: controller.getSortByParameter(),
        alphabeticalSortLanguage: controller.sortLemmaLanguageForApiRequest,
        search: controller.searchQuery.trim().isNotEmpty ? controller.searchQuery.trim() : null,
        visibleLanguageCodes: visibleLanguages,
        topicIds: effectiveTopicIds,
        includeWithoutTopic: controller.showLemmasWithoutTopic,
        hasImages: controller.getEffectiveHasImages(),
        hasAudio: controller.getEffectiveHasAudio(),
        isComplete: controller.getEffectiveIsComplete(),
        leitnerBins: controller.getEffectiveLeitnerBinsForUser(),
        learningStatus: controller.getEffectiveLearningStatus(),
      );

      final List<dynamic>? itemsData = result['items'] as List<dynamic>?;
      if (itemsData == null) return null;

      final items = itemsData
          .map((json) => PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
          .toList();
      allFilteredItems.addAll(items);
      hasMorePages = result['has_next'] as bool? ?? false;
      currentPage++;
    }

    bool isFieldMissing(String? field) => field == null || field.trim().isEmpty;
    bool isCardComplete(DictionaryCard card) =>
        !isFieldMissing(card.translation) &&
        !isFieldMissing(card.ipa) &&
        !isFieldMissing(card.description);

    final currentUserId = controller.currentUser?.id;
    final conceptIds = <int>[];
    final conceptTerms = <int, String>{};
    final conceptMissingLanguages = <int, List<String>>{};

    for (final item in allFilteredItems) {
      // Only generate for concepts owned by the current user
      if (currentUserId != null && item.userId != currentUserId) continue;

      final missingLanguages = <String>[];
      for (final lang in visibleLanguages) {
        final matchingCards = item.cards.where(
          (card) => card.languageCode.toLowerCase() == lang.toLowerCase(),
        );
        if (matchingCards.isEmpty) {
          missingLanguages.add(lang.toUpperCase());
        } else {
          final card = matchingCards.first;
          if (!isCardComplete(card)) missingLanguages.add(lang.toUpperCase());
        }
      }
      if (missingLanguages.isNotEmpty) {
        conceptIds.add(item.conceptId);
        conceptTerms[item.conceptId] = item.conceptTerm ?? 'Unknown';
        conceptMissingLanguages[item.conceptId] = missingLanguages;
      }
    }

    if (conceptIds.isEmpty) return null;
    return {
      'conceptIds': conceptIds,
      'conceptTerms': conceptTerms,
      'conceptMissingLanguages': conceptMissingLanguages,
    };
  }

  /// Returns the number of cards (concepts) that would be generated, or null on error/empty.
  Future<int?> getConceptsToGenerateCount() async {
    final preview = await getConceptsToGeneratePreview();
    return preview?['cardCount'] as int?;
  }

  /// Returns card count and lemmas per language from the generate-preview API.
  /// Count is: cards that (1) are owned by the logged-in user and (2) match the current
  /// filters (topic, search, visible languages, hasImages, hasAudio, etc.).
  /// Keys: cardCount (int), lemmasPerLanguage (Map<String, int>). Returns null on error.
  Future<Map<String, dynamic>?> getConceptsToGeneratePreview() async {
    final visibleLanguages = controller.visibleLanguageCodes;
    if (visibleLanguages.isEmpty) return null;
    final effectiveTopicIds = controller.getEffectiveTopicIds();
    final result = await DictionaryService.instance.getGeneratePreview(
      userId: controller.currentUser?.id,
      visibleLanguageCodes: visibleLanguages,
      search: controller.searchQuery.trim().isNotEmpty ? controller.searchQuery.trim() : null,
      topicIds: effectiveTopicIds,
      includeWithoutTopic: controller.showLemmasWithoutTopic,
      hasImages: controller.getEffectiveHasImages(),
      hasAudio: controller.getEffectiveHasAudio(),
      isComplete: controller.getEffectiveIsComplete(),
      leitnerBins: controller.getEffectiveLeitnerBinsForUser(),
      learningStatus: controller.getEffectiveLearningStatus(),
      onlyOwnConcepts: true,
    );
    if (result == null) return null;
    return {
      'cardCount': result['cardCount'] as int? ?? 0,
      'lemmasPerLanguage': result['lemmasPerLanguage'] as Map<String, int>? ?? {},
    };
  }

  Future<void> handleGenerateLemmas() async {
    final visibleLanguages = controller.visibleLanguageCodes;
    if (visibleLanguages.isEmpty) {
      AppSnackbar.showError(context, 'Please select at least one visible language');
      return;
    }

    setState();
    setIsLoadingConcepts(true);

    try {
      final data = await fetchConceptsToGenerate();
      if (data == null || !mounted()) {
        setState();
        setIsLoadingConcepts(false);
        if (mounted()) {
          AppSnackbar.showError(context, 'Failed to load concepts for generation');
        }
        return;
      }

      List<int> conceptIds = data['conceptIds'] as List<int>;
      Map<int, String> conceptTerms = data['conceptTerms'] as Map<int, String>;
      Map<int, List<String>> conceptMissingLanguages = data['conceptMissingLanguages'] as Map<int, List<String>>;

      if (conceptIds.isEmpty) {
        setState();
        setIsLoadingConcepts(false);
        if (mounted()) {
          AppSnackbar.showWarning(context, 'No concepts found that need cards for the visible languages');
        }
        return;
      }

      // Cap at daily quota so we generate the first N cards the user has quota for
      final quotaResult = await ConceptService.getDailyQuota();
      final remaining = (quotaResult['success'] == true && quotaResult['data'] != null)
          ? (quotaResult['data'] as Map<String, dynamic>)['remaining_today'] as int?
          : null;
      final cap = (remaining != null && remaining > 0)
          ? min(conceptIds.length, remaining)
          : 0;

      if (cap <= 0) {
        setState();
        setIsLoadingConcepts(false);
        if (mounted()) {
          AppSnackbar.showError(context, 'No cards left for generation today. Try again tomorrow.');
        }
        return;
      }

      if (cap < conceptIds.length) {
        conceptIds = conceptIds.sublist(0, cap);
        conceptTerms = Map.fromEntries(conceptTerms.entries.where((e) => conceptIds.contains(e.key)));
        conceptMissingLanguages = Map.fromEntries(conceptMissingLanguages.entries.where((e) => conceptIds.contains(e.key)));
      }

      setState();
      setIsLoadingConcepts(false);

      if (mounted()) {
        AppSnackbar.showSuccessShort(context, 'You\'ll be notified when lemma generation is done.');
      }

      final currentUserId = controller.currentUser?.id;
      if (currentUserId == null) {
        setState();
        setIsLoadingConcepts(false);
        return;
      }

      cardGenerationState.startGeneration(
        totalConcepts: conceptIds.length,
        conceptIds: conceptIds,
        conceptTerms: conceptTerms,
        conceptMissingLanguages: conceptMissingLanguages,
      );
      final store = Provider.of<CardProcessingStore>(context, listen: false);
      store.setCurrentlyGeneratingConceptId(conceptIds.isNotEmpty ? conceptIds[0] : null);

      await CardGenerationBackgroundService.startTask(
        userId: currentUserId,
        conceptIds: conceptIds,
        conceptTerms: conceptTerms,
        conceptMissingLanguages: conceptMissingLanguages,
        selectedLanguages: visibleLanguages,
      );

      // Capture token so job continues after logout or when another user logs in
      final taskAuthToken = await TokenStorage.getToken();

      // Pass state in memory so executeTask doesn't rely on reading back from SharedPreferences
      CardGenerationBackgroundService.executeTask(
        userId: currentUserId,
        taskAuthToken: taskAuthToken,
        initialState: {
          'conceptIds': conceptIds,
          'conceptTerms': conceptTerms,
          'conceptMissingLanguages': conceptMissingLanguages,
          'selectedLanguages': visibleLanguages,
        },
      ).catchError((error) {
        print('Error in background task: $error');
        return <String, dynamic>{
          'success': false,
          'message': 'Task failed: $error',
        };
      });

      cardGenerationState.startProgressPolling(
        currentUserId,
        onCardGenerationComplete,
        onProgressUpdate: (currentConceptId, _) {
          store.setCurrentlyGeneratingConceptId(currentConceptId);
        },
      );
    } catch (e) {
      setState();
      setIsLoadingConcepts(false);
      if (mounted()) {
        AppSnackbar.showError(context, 'Error: ${e.toString()}');
      }
    }
  }
}

