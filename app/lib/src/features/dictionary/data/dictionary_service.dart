import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/features/shared/domain/filter_config.dart';

/// Unified dictionary service for querying, mutating, and generating dictionary data.
class DictionaryService {
  final ApiClient _apiClient;

  DictionaryService(this._apiClient);

  /// Default instance for backward compatibility.
  /// In the future, prefer dependency injection instead of using this static instance.
  static final DictionaryService instance = DictionaryService(ApiClient());

  // ============================================================================
  // Query Methods
  // ============================================================================

  /// Get dictionary cards for a user's source and target languages, paired by concept_id.
  /// If userId is null, returns English-only dictionary for logged-out users.
  ///
  /// Throws [ApiException] on error.
  Future<Map<String, dynamic>> getDictionary({
    int? userId,
    int page = 1,
    int pageSize = 20,
    String sortBy = 'alphabetical', // Options: 'alphabetical', 'recent'
    /// When [sortBy] is alphabetical or topic, lemma language to sort by (card front language).
    String? alphabeticalSortLanguage,
    String? search,
    List<String> visibleLanguageCodes = const [],
    List<int> topicIds =
        const [], // Selected topic IDs; empty = no topics selected
    bool includeWithoutTopic = false, // Include concepts without a topic
    int?
        hasImages, // 1 = include only concepts with images, 0 = include only concepts without images, null = include all
    int?
        hasAudio, // 1 = include only concepts with audio, 0 = include only concepts without audio, null = include all
    int?
        isComplete, // 1 = include only complete concepts, 0 = include only incomplete concepts, null = include all
    String?
        leitnerBins, // Comma-separated list of bin numbers, or null if all bins selected
    String?
        learningStatus, // Comma-separated list, or null if all statuses selected
  }) async {
    // Create FilterConfig from parameters (always send topic_ids: "" or "1,2,3")
    final filterConfig = FilterConfig(
      userId: userId,
      visibleLanguages: visibleLanguageCodes.isNotEmpty
          ? visibleLanguageCodes.join(',')
          : null,
      topicIds: topicIds.isEmpty ? '' : topicIds.join(','),
      includeWithoutTopic: includeWithoutTopic,
      hasImages: hasImages,
      hasAudio: hasAudio,
      isComplete: isComplete,
      search: search,
      leitnerBins: leitnerBins,
      learningStatus: learningStatus,
    );

    // Create request body
    final requestBody = <String, dynamic>{
      'filter_config': filterConfig.toJson(),
      'page': page,
      'page_size': pageSize,
      'sort_by': sortBy,
    };
    if (alphabeticalSortLanguage != null &&
        alphabeticalSortLanguage.trim().isNotEmpty) {
      requestBody['alphabetical_sort_language'] =
          alphabeticalSortLanguage.trim().toLowerCase();
    }

    final data = await _apiClient.post('/dictionary', body: requestBody)
        as Map<String, dynamic>;
    final List<dynamic> items = data['items'] as List<dynamic>;
    return {
      'items': items,
      'total': data['total'] as int,
      'page': data['page'] as int,
      'page_size': data['page_size'] as int,
      'has_next': data['has_next'] as bool,
      'has_previous': data['has_previous'] as bool,
      'total_concepts_with_term': data['total_concepts_with_term'] as int?,
      'total_concepts_without_topic':
          data['total_concepts_without_topic'] as int?,
    };
  }

  /// Get concept counts for multiple topics in one request. Replaces N× getDictionary(..., pageSize: 1).
  /// [topicUserPairs] is (topicId, userId) pairs; userId is typically topic.createdByUserId.
  /// Returns { 'counts': { 'topicId': count, ... } } or null on error.
  Future<Map<String, dynamic>?> getTopicCounts({
    required List<MapEntry<int, int?>> topicUserPairs,
    required List<String> visibleLanguageCodes,
  }) async {
    if (topicUserPairs.isEmpty) return {'counts': <String, int>{}};
    final requestBody = {
      'items': topicUserPairs
          .map((e) => {
                'topic_id': e.key,
                if (e.value != null) 'user_id': e.value,
              })
          .toList(),
      'visible_language_codes': visibleLanguageCodes,
    };
    try {
      final data = await _apiClient.post('/dictionary/topic-counts',
          body: requestBody) as Map<String, dynamic>?;
      if (data == null) return null;
      final counts = data['counts'] as Map<String, dynamic>?;
      return counts != null
          ? {
              'counts': Map<String, int>.from(counts.map((k, v) =>
                  MapEntry(k, v is int ? v : (v is num ? v.toInt() : 0))))
            }
          : null;
    } catch (_) {
      return null;
    }
  }

  /// Get generate-preview counts (affected cards and lemmas per language). Same filters as dictionary.
  /// When [onlyOwnConcepts] is true, only concepts owned by [userId] are counted (for generation).
  /// Returns { total_affected_cards: int, lemmas_per_language: [ { language_code, count } ] } or null on error.
  Future<Map<String, dynamic>?> getGeneratePreview({
    int? userId,
    List<String> visibleLanguageCodes = const [],
    String? search,
    List<int>? topicIds,
    bool includeWithoutTopic = false,
    int? hasImages,
    int? hasAudio,
    int? isComplete,
    String? leitnerBins,
    String? learningStatus,
    bool onlyOwnConcepts = false,
  }) async {
    final filterConfig = FilterConfig(
      userId: userId,
      visibleLanguages: visibleLanguageCodes.isNotEmpty
          ? visibleLanguageCodes.join(',')
          : null,
      topicIds:
          (topicIds == null || topicIds.isEmpty) ? '' : topicIds.join(','),
      includeWithoutTopic: includeWithoutTopic,
      hasImages: hasImages,
      hasAudio: hasAudio,
      isComplete: isComplete,
      search: search,
      onlyOwnConcepts: onlyOwnConcepts ? true : null,
    );
    final requestBody = {
      'filter_config': filterConfig.toJson(),
      'page': 1,
      'page_size': 1,
      'sort_by': 'alphabetical',
    };
    try {
      final data = await _apiClient.post('/dictionary/generate-preview',
          body: requestBody) as Map<String, dynamic>;
      final total = data['total_affected_cards'] as int? ?? 0;
      final perLang = data['lemmas_per_language'] as List<dynamic>? ?? [];
      final lemmasPerLanguage = <String, int>{};
      for (final e in perLang) {
        final m = e as Map<String, dynamic>;
        final code = (m['language_code'] as String? ?? '').toLowerCase();
        final count = m['count'] as int? ?? 0;
        lemmasPerLanguage[code] = count;
      }
      return {
        'total_affected_cards': total,
        'cardCount': total,
        'lemmas_per_language': perLang,
        'lemmasPerLanguage': lemmasPerLanguage,
      };
    } on ApiException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Get the total count of concepts visible to the user.
  ///
  /// Throws [ApiException] on error.
  Future<int> getConceptCountTotal({int? userId}) async {
    final path = userId != null
        ? '/concepts/count/total?user_id=$userId'
        : '/concepts/count/total';

    final data = await _apiClient.get(path) as Map<String, dynamic>;
    return data['count'] as int;
  }

  /// Get a single concept by ID with all its lemmas.
  ///
  /// Throws [ApiException] on error.
  Future<Map<String, dynamic>> getConceptById({
    required int conceptId,
    List<String> visibleLanguageCodes = const [],
    int? userId,
  }) async {
    // Fetch concept and lemmas separately and construct the PairedDictionaryItem
    return await _getConceptByIdFallback(conceptId, visibleLanguageCodes,
        userId: userId);
  }

  /// Get concept data only (for progressive loading).
  ///
  /// Throws [ApiException] on error.
  Future<Map<String, dynamic>> getConceptDataOnly(int conceptId) async {
    return await _fetchConceptData(conceptId);
  }

  /// Get lemmas for a concept (for progressive loading).
  ///
  /// Throws [ApiException] on error.
  Future<List<dynamic>> getLemmasOnly(
    int conceptId,
    List<String> visibleLanguageCodes, {
    int? userId,
    String? nativeLanguageCode,
  }) async {
    return await _fetchLemmas(
      conceptId,
      visibleLanguageCodes,
      userId: userId,
      nativeLanguageCode: nativeLanguageCode,
    );
  }

  /// Get topic data (for progressive loading).
  ///
  /// Returns null if topic not found.
  /// Throws [ApiException] on error.
  Future<Map<String, dynamic>?> getTopicDataOnly(int? topicId) async {
    if (topicId == null) return null;
    try {
      return await _apiClient.get('/topics/$topicId', skipAuth: true)
          as Map<String, dynamic>;
    } on NotFoundException {
      return null;
    }
  }

  // ============================================================================
  // Mutation Methods
  // ============================================================================

  /// Create a lemma for a concept (user-provided phrase). Use when the lemma does not exist yet (e.g. placeholder).
  ///
  /// Throws [ApiException] on error.
  Future<Map<String, dynamic>> createCard({
    required int conceptId,
    required String languageCode,
    required String translation,
    List<Map<String, String>> scriptTexts = const [],
    String? ipa,
    String? description,
  }) async {
    final body = <String, dynamic>{
      'concept_id': conceptId,
      'language_code': languageCode.toLowerCase(),
      'translation': translation.trim(),
    };
    if (scriptTexts.isNotEmpty) {
      body['script_texts'] = scriptTexts
          .map((row) => {
                'script_code': (row['script_code'] ?? '').trim().toLowerCase(),
                'text': (row['text'] ?? '').trim(),
              })
          .where((row) =>
              (row['script_code'] ?? '').isNotEmpty &&
              (row['text'] ?? '').isNotEmpty)
          .toList();
    }
    if (ipa != null && ipa.trim().isNotEmpty) body['ipa'] = ipa.trim();
    if (description != null && description.trim().isNotEmpty) {
      body['description'] = description.trim();
    }

    final card =
        await _apiClient.post('/lemmas', body: body) as Map<String, dynamic>;
    final newId = card['id'];
    if (newId is int && newId > 0) {
      await GrammarBreakdownService.invalidateForLemma(lemmaId: newId);
    }
    return card;
  }

  /// Update a lemma's translation, IPA and/or description.
  ///
  /// Throws [ApiException] on error.
  Future<Map<String, dynamic>> updateCard({
    required int cardId,
    String? translation,
    List<Map<String, String>>? scriptTexts,
    String? ipa,
    String? description,
  }) async {
    final body = <String, dynamic>{};
    if (translation != null) {
      body['translation'] = translation;
    }
    if (scriptTexts != null) {
      body['script_texts'] = scriptTexts
          .map((row) => {
                'script_code': (row['script_code'] ?? '').trim().toLowerCase(),
                'text': (row['text'] ?? '').trim(),
              })
          .where((row) =>
              (row['script_code'] ?? '').isNotEmpty &&
              (row['text'] ?? '').isNotEmpty)
          .toList();
    }
    if (description != null) {
      body['description'] = description;
    }
    if (ipa != null) {
      body['ipa'] = ipa;
    }

    final card = await _apiClient.put('/lemmas/$cardId', body: body)
        as Map<String, dynamic>;
    await GrammarBreakdownService.invalidateForLemma(lemmaId: cardId);
    return card;
  }

  /// Delete a concept and all its associated lemmas.
  ///
  /// Throws [ApiException] on error.
  Future<void> deleteConcept({
    required int conceptId,
  }) async {
    await _apiClient.delete('/concepts/$conceptId');
  }

  /// Update a concept's term, description, topic, and optionally photo metadata.
  ///
  /// Throws [ApiException] on error.
  /// Set [updatePhotoMetadata] true to send [photoCreatedAt] (null clears on server).
  Future<Map<String, dynamic>> updateConcept({
    required int conceptId,
    String? term,
    String? description,
    String? attribution,
    int? topicId, // Deprecated, use topicIds instead
    List<int>? topicIds,
    bool updatePhotoMetadata = false,
    DateTime? photoCreatedAt,
  }) async {
    final body = <String, dynamic>{};
    // Always send term if provided (it's required for the update)
    // The term should already be trimmed by the caller, but we trim again for safety
    if (term != null) {
      body['term'] = term.trim();
    }
    if (description != null) {
      body['description'] = description;
    }
    if (attribution != null) {
      body['attribution'] = attribution;
    }
    // Send topic_ids if provided (preferred over topicId)
    if (topicIds != null) {
      body['topic_ids'] = topicIds;
    } else if (topicId != null) {
      // Backward compatibility: if topicId is provided, use it as a single-item list
      body['topic_ids'] = [topicId];
    }
    if (updatePhotoMetadata) {
      body['photo_created_at'] = photoCreatedAt?.toUtc().toIso8601String();
    }

    final concept = await _apiClient.put('/concepts/$conceptId', body: body)
        as Map<String, dynamic>;
    return concept;
  }

  // ============================================================================
  // Generation Methods
  // ============================================================================

  /// Start generating descriptions for cards that don't have descriptions.
  ///
  /// Throws [ApiException] on error.
  Future<Map<String, dynamic>> startGenerateDescriptions({
    int? userId,
  }) async {
    final path =
        '/flashcards/generate-descriptions${userId != null ? '?user_id=$userId' : ''}';
    final data = await _apiClient.post(path) as Map<String, dynamic>;
    return {
      'task_id': data['task_id'] as String,
      'total_concepts': data['total_concepts'] as int,
      'message': data['message'] as String?,
    };
  }

  /// Get the status of a description generation task.
  ///
  /// Throws [ApiException] on error.
  Future<Map<String, dynamic>> getDescriptionGenerationStatus({
    required String taskId,
  }) async {
    final data =
        await _apiClient.get('/flashcards/generate-descriptions/$taskId/status')
            as Map<String, dynamic>;
    return {
      'task_id': data['task_id'] as String,
      'status': data['status'] as String,
      'progress': data['progress'] as Map<String, dynamic>,
      'message': data['message'] as String?,
    };
  }

  // ============================================================================
  // Private Helper Methods
  // ============================================================================

  /// Fetch concept data by ID
  Future<Map<String, dynamic>> _fetchConceptData(int conceptId,
      {int? userId}) async {
    final path = userId != null
        ? '/concepts/$conceptId?user_id=$userId'
        : '/concepts/$conceptId';
    return await _apiClient.get(path, skipAuth: true) as Map<String, dynamic>;
  }

  /// Fetch lemmas for a concept
  Future<List<dynamic>> _fetchLemmas(
    int conceptId,
    List<String> visibleLanguageCodes, {
    int? userId,
    String? nativeLanguageCode,
  }) async {
    final params = <String, String>{};
    if (userId != null) {
      params['user_id'] = '$userId';
    }
    final nativeCode = nativeLanguageCode?.trim().toLowerCase();
    if (nativeCode != null && nativeCode.isNotEmpty) {
      params['native_language_code'] = nativeCode;
    }
    final query = params.entries.map((e) => '${e.key}=${e.value}').join('&');
    final path = query.isEmpty
        ? '/lemmas/concept/$conceptId'
        : '/lemmas/concept/$conceptId?$query';
    // Send auth when userId is set so the API returns user progress data (leitner_bin, last/next review).
    final lemmasData =
        await _apiClient.get(path, skipAuth: userId == null) as List<dynamic>;

    // Filter lemmas by visible languages if provided
    if (visibleLanguageCodes.isNotEmpty) {
      return lemmasData.where((lemma) {
        final langCode =
            (lemma as Map<String, dynamic>)['language_code'] as String?;
        return langCode != null &&
            visibleLanguageCodes.contains(langCode.toLowerCase());
      }).toList();
    }

    return lemmasData;
  }

  /// Fallback method to get concept by ID by fetching concept and lemmas separately
  /// Now uses parallel API calls for better performance
  Future<Map<String, dynamic>> _getConceptByIdFallback(
    int conceptId,
    List<String> visibleLanguageCodes, {
    int? userId,
    String? nativeLanguageCode,
  }) async {
    // Start all API calls in parallel
    final conceptFuture = _fetchConceptData(conceptId, userId: userId);
    final lemmasFuture = _fetchLemmas(
      conceptId,
      visibleLanguageCodes,
      userId: userId,
      nativeLanguageCode: nativeLanguageCode,
    );

    // Wait for concept data first (needed to check for topic_id)
    final conceptData = await conceptFuture;
    final topicId = conceptData['topic_id'] as int?;

    // Start topic fetch if needed, otherwise use completed future
    final topicFuture = getTopicDataOnly(topicId);

    // Wait for lemmas and topic in parallel
    final results = await Future.wait([
      lemmasFuture,
      topicFuture,
    ]);

    final lemmasData = results[0] as List<dynamic>;
    final topicData = results[1] as Map<String, dynamic>?;

    // Extract topic information
    String? topicName;
    String? topicDescription;
    String? topicIcon;
    if (topicData != null) {
      topicName = topicData['name'] as String?;
      topicDescription = topicData['description'] as String?;
      topicIcon = topicData['icon'] as String?;
    }

    // Construct PairedDictionaryItem format from concept + lemmas
    final item = <String, dynamic>{
      'concept_id': conceptId,
      'lemmas': lemmasData,
      'concept_term': conceptData['term'],
      'concept_description': conceptData['description'],
      'concept_attribution': conceptData['attribution'],
      'image_url': conceptData['image_url'],
      'image_path_1': conceptData['image_path_1'],
      'photo_created_at': conceptData['photo_created_at'],
      'topic_id': topicId,
      'topic_name': topicName,
      'topic_description': topicDescription,
      'topic_icon': topicIcon,
    };

    return {
      'item': item,
    };
  }
}
