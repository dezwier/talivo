import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/filter_config.dart';
import 'package:archipelago/src/utils/ipa_utils.dart';
import 'package:archipelago/src/utils/text_utils.dart';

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
  /// [includeTotalCount] must be true when the caller displays `total` as a
  /// catalog size. Otherwise the API returns a pagination watermark
  /// (`offset + page length + 1` when another page exists), e.g. 21 for a
  /// 20-item first page of a large public topic.
  ///
  /// Throws [ApiException] on error.
  Future<Map<String, dynamic>> getDictionary({
    int? userId,
    int page = 1,
    int pageSize = 20,
    String sortBy =
        'alphabetical', // Options: 'alphabetical', 'recent', 'recent_asc', 'random'
    /// When [sortBy] is random: the shuffle, the same for every page of one list.
    int? randomSeed,
    String? search,
    List<String> visibleLanguageCodes = const [],
    List<int>? topicIds =
        const [], // null = no topic filter; empty = none selected
    List<int>? availableTopicIds,
    bool includeWithoutTopic = false, // Include concepts without a topic
    int?
        hasImages, // 1 = include only concepts with images, 0 = include only concepts without images, null = include all
    int?
        hasAudio, // 1 = include only concepts with audio, 0 = include only concepts without audio, null = include all
    int?
        isComplete, // 1 = include only complete concepts, 0 = include only incomplete concepts, null = include all
    String?
        leitnerBins, // Comma-separated list of bin numbers, or null if all bins selected
    String? cardKinds, // Comma-separated list, or null if all kinds selected
    String? wordTypes,
    bool includeTotalCount = false,
  }) async {
    // null topic_ids = no topic filter; "" = none selected; "1,2,3" = those decks
    final filterConfig = FilterConfig(
      userId: userId,
      visibleLanguages: visibleLanguageCodes.isNotEmpty
          ? visibleLanguageCodes.join(',')
          : null,
      topicIds: topicIds == null
          ? null
          : (topicIds.isEmpty ? '' : topicIds.join(',')),
      availableTopicIds: availableTopicIds == null || availableTopicIds.isEmpty
          ? null
          : (availableTopicIds.toList()..sort()).join(','),
      includeWithoutTopic: includeWithoutTopic,
      hasImages: hasImages,
      hasAudio: hasAudio,
      isComplete: isComplete,
      search: search,
      leitnerBins: leitnerBins,
      cardKinds: cardKinds,
      wordTypes: wordTypes,
    );

    // Create request body
    final requestBody = <String, dynamic>{
      'filter_config': filterConfig.toJson(),
      'page': page,
      'page_size': pageSize,
      'sort_by': sortBy,
    };
    if (sortBy == 'random' && randomSeed != null) {
      requestBody['random_seed'] = randomSeed;
    }
    if (includeTotalCount) {
      requestBody['include_total_count'] = true;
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

  /// Every card of [kind] the user has, as the API sends them, in course order: the largest pages
  /// the API gives, one after the other.
  ///
  /// Throws [ApiException] when a page fails, and [StateError] once [stillWanted] says no.
  Future<List<Map<String, dynamic>>> wholeList({
    required int userId,
    required CardKind kind,
    required List<String> visibleLanguageCodes,
    bool Function()? stillWanted,
  }) async {
    final items = <int, Map<String, dynamic>>{}; // a card that moved to a later page comes once
    for (var page = 1, hasNext = true; hasNext; page++) {
      if (stillWanted?.call() == false) throw StateError('The whole list is no longer wanted');
      final result = await getDictionary(
        userId: userId,
        page: page,
        pageSize: 100,
        sortBy: 'pack',
        visibleLanguageCodes: visibleLanguageCodes,
        topicIds: null,
        includeWithoutTopic: true,
        cardKinds: kind.apiValue,
      );
      for (final item in (result['items'] as List<dynamic>).cast<Map<String, dynamic>>()) {
        items[item['concept_id'] as int] = item;
      }
      hasNext = result['has_next'] as bool;
    }
    return items.values.toList();
  }

  /// Cheap without-topic count for the filter sheet. Does not load cards.
  Future<int?> getFacetCounts({
    required int userId,
    required List<String> visibleLanguageCodes,
    String? cardKinds,
  }) async {
    if (visibleLanguageCodes.isEmpty) return null;
    final filterConfig = FilterConfig(
      userId: userId,
      visibleLanguages: visibleLanguageCodes.join(','),
      cardKinds: cardKinds,
    );
    try {
      final data = await _apiClient.post(
        '/dictionary/facet-counts',
        body: {'filter_config': filterConfig.toJson()},
      ) as Map<String, dynamic>?;
      if (data == null) return null;
      final value = data['total_concepts_without_topic'];
      if (value is int) return value;
      if (value is num) return value.toInt();
      return null;
    } catch (_) {
      return null;
    }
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

  /// Get the total count of concepts visible to the user, of [kind] only when given.
  ///
  /// Throws [ApiException] on error.
  Future<int> getConceptCountTotal({int? userId, CardKind? kind}) async {
    final data = await _apiClient.get(
      '/concepts/count/total',
      queryParameters: {
        if (userId != null) 'user_id': '$userId',
        if (kind != null) 'kind': kind.apiValue,
      },
    ) as Map<String, dynamic>;
    return data['count'] as int;
  }

  /// Get a single concept by ID with all its lemmas.
  ///
  /// Throws [ApiException] on error.
  Future<Map<String, dynamic>> getConceptById({
    required int conceptId,
    List<String> visibleLanguageCodes = const [],
    String? nativeLanguageCode,
  }) async {
    // Fetch concept and lemmas separately and construct the PairedDictionaryItem
    return await _getConceptByIdFallback(conceptId, visibleLanguageCodes,
        nativeLanguageCode: nativeLanguageCode);
  }

  /// Get lemmas for a concept (for progressive loading).
  ///
  /// Throws [ApiException] on error.
  Future<List<dynamic>> getLemmasOnly(
    int conceptId,
    List<String> visibleLanguageCodes, {
    String? nativeLanguageCode,
    bool includeHiddenScripts = false,
  }) async {
    return await _fetchLemmas(
      conceptId,
      visibleLanguageCodes,
      nativeLanguageCode: nativeLanguageCode,
      includeHiddenScripts: includeHiddenScripts,
    );
  }

  /// Get topic data (for progressive loading).
  ///
  /// Returns null if topic not found.
  /// Throws [ApiException] on error.
  Future<Map<String, dynamic>?> getTopicDataOnly(int? topicId) async {
    if (topicId == null) return null;
    try {
      // Use auth when available so private / shared topics resolve (public still works without a token).
      return await _apiClient.get('/topics/$topicId', skipAuth: false)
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
    final normalizedIpa = normalizeIpaOrNull(ipa);
    if (normalizedIpa != null) body['ipa'] = normalizedIpa;
    if (description != null && description.trim().isNotEmpty) {
      body['description'] =
          normalizedDescriptionText(description.trim()) ?? description.trim();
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
      final trimmed = description.trim();
      body['description'] =
          trimmed.isEmpty ? trimmed : ensureDescriptionCapitalized(trimmed);
    }
    if (ipa != null) {
      body['ipa'] = normalizeIpa(ipa);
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
      final trimmed = description.trim();
      body['description'] =
          trimmed.isEmpty ? trimmed : ensureDescriptionCapitalized(trimmed);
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
  // Private Helper Methods
  // ============================================================================

  /// Fetch concept data by ID. Sent with auth: the API returns 404 unless
  /// the caller may see the card.
  Future<Map<String, dynamic>> _fetchConceptData(int conceptId) async {
    return await _apiClient.get('/concepts/$conceptId')
        as Map<String, dynamic>;
  }

  /// Fetch lemmas for a concept
  Future<List<dynamic>> _fetchLemmas(
    int conceptId,
    List<String> visibleLanguageCodes, {
    String? nativeLanguageCode,
    bool includeHiddenScripts = false,
  }) async {
    final params = <String, String>{};
    final nativeCode = nativeLanguageCode?.trim().toLowerCase();
    if (nativeCode != null && nativeCode.isNotEmpty) {
      params['native_language_code'] = nativeCode;
    }
    if (includeHiddenScripts) {
      params['include_hidden_scripts'] = 'true';
    }
    final query = params.entries.map((e) => '${e.key}=${e.value}').join('&');
    final path = query.isEmpty
        ? '/lemmas/concept/$conceptId'
        : '/lemmas/concept/$conceptId?$query';
    // Sent with auth: visibility and progress (leitner_bin, reviews) follow the caller.
    final lemmasData = await _apiClient.get(path) as List<dynamic>;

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
    String? nativeLanguageCode,
  }) async {
    final conceptFuture = _fetchConceptData(conceptId);
    final lemmasFuture = _fetchLemmas(
      conceptId,
      visibleLanguageCodes,
      nativeLanguageCode: nativeLanguageCode,
    );

    final Map<String, dynamic> conceptData;
    try {
      conceptData = await conceptFuture;
    } catch (_) {
      // The concept's error is the one thrown; the lemmas' would go uncaught.
      lemmasFuture.ignore();
      rethrow;
    }
    final topicIds = _topicIdsFromConceptPayload(conceptData);
    final topicFutures = <Future<Map<String, dynamic>?>>[
      for (final id in topicIds) getTopicDataOnly(id),
    ];

    final parallelResults = await Future.wait<Object?>([
      lemmasFuture,
      ...topicFutures,
    ]);

    final lemmasData = parallelResults.first as List<dynamic>;
    final topicDetails =
        parallelResults.skip(1).map((e) => e as Map<String, dynamic>?).toList();

    final topicsList = <Map<String, dynamic>>[];
    for (var i = 0; i < topicIds.length; i++) {
      final tid = topicIds[i];
      final topicData = i < topicDetails.length ? topicDetails[i] : null;
      topicsList.add({
        'id': tid,
        'name': (topicData?['name'] as String?) ?? '',
        'icon': topicData?['icon'] as String?,
      });
    }

    final int? topicId = topicIds.isNotEmpty ? topicIds.first : null;
    String? topicName;
    String? topicDescription;
    String? topicIcon;
    if (topicsList.isNotEmpty) {
      topicName = topicsList.first['name'] as String?;
      topicDescription = null;
      topicIcon = topicsList.first['icon'] as String?;
    }

    final rawUserId = conceptData['user_id'];
    final int? ownerUserId = rawUserId is int
        ? rawUserId
        : rawUserId is num
            ? rawUserId.toInt()
            : null;

    // Construct PairedDictionaryItem format from concept + lemmas
    final item = <String, dynamic>{
      'concept_id': conceptId,
      'user_id': ownerUserId,
      'kind': conceptData['kind'],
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
      'topics': topicsList,
    };

    return {
      'item': item,
    };
  }

  /// Reads [topic_ids] from GET /concepts/:id JSON (see [ConceptResponse]).
  static List<int> _topicIdsFromConceptPayload(
      Map<String, dynamic> conceptData) {
    final raw = conceptData['topic_ids'];
    if (raw is! List<dynamic>) return [];
    final ids = <int>[];
    for (final e in raw) {
      if (e is int) {
        ids.add(e);
      } else if (e is num) {
        ids.add(e.toInt());
      }
    }
    return ids;
  }
}
