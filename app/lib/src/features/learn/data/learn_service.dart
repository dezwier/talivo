import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/filter_config.dart';

/// Service for learning feature - retrieving new cards for learning
class LearnService {
  /// Get configured script options for a language.
  static Future<List<Map<String, dynamic>>> getLanguageScripts({
    required String languageCode,
  }) async {
    try {
      final data = await ApiClient()
          .get('/languages/${languageCode.toLowerCase()}/scripts')
          as Map<String, dynamic>;
      final scripts = data['scripts'] as List<dynamic>? ?? [];
      return scripts
          .whereType<Map<String, dynamic>>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    } on ApiException {
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Get new cards (concepts with/without cards for the user in learning language).
  /// When [cardMode] is 'auto', backend returns due cards first or new cards in a single call.
  /// Returns a map with: success, concepts, native_language, counts, due_concept_ids, due_cards_count,
  /// and when card_mode=auto: effective_card_mode ('learned' | 'new').
  static Future<Map<String, dynamic>> getNewCards({
    required int userId,
    required String language,
    String? nativeLanguage,
    int? maxN,
    String? search,
    List<int>? topicIds,
    bool includeWithoutTopic = true,
    int? hasImages,
    int? hasAudio,
    int? isComplete,
    bool includeWithUserLemma = false,
    bool includeWithoutUserLemma = true,
    String? leitnerBins,
    String? learningStatus,
    List<String>? learningScriptCodes,
    /// When 'auto', one API call: due first, else new. Backend returns effective_card_mode.
    String? cardMode,
    /// Optional fixed concept to generate a lesson for (drawer single-card mode).
    int? conceptId,
  }) async {
    final filterConfig = FilterConfig(
      userId: userId,
      visibleLanguages: null,
      topicIds: topicIds != null && topicIds.isNotEmpty ? topicIds.join(',') : null,
      includeWithoutTopic: includeWithoutTopic,
      hasImages: hasImages,
      hasAudio: hasAudio,
      isComplete: isComplete,
      search: search,
      leitnerBins: leitnerBins,
      learningStatus: learningStatus,
    );

    final requestBody = <String, dynamic>{
      'filter_config': filterConfig.toJson(),
      'language': language,
      if (nativeLanguage != null && nativeLanguage.isNotEmpty) 'native_language': nativeLanguage,
      if (maxN != null) 'max_n': maxN,
      'include_with_user_lemma': includeWithUserLemma,
      'include_without_user_lemma': includeWithoutUserLemma,
      if (conceptId != null) 'concept_id': conceptId,
      if (learningScriptCodes != null && learningScriptCodes.isNotEmpty)
        'learning_script_codes': learningScriptCodes,
    };
    if (cardMode != null && cardMode.isNotEmpty) {
      requestBody['card_mode'] = cardMode;
    }

    try {
      final responseData = await ApiClient().post('/lessons/generate', body: requestBody) as Map<String, dynamic>;
      final conceptsList = responseData['concepts'] as List<dynamic>;
      final nativeLang = responseData['native_language'] as String?;
      final totalConceptsCount = responseData['total_concepts_count'] as int? ?? 0;
      final filteredConceptsCount = responseData['filtered_concepts_count'] as int? ?? 0;
      final conceptsWithBothLanguagesCount = responseData['concepts_with_both_languages_count'] as int? ?? 0;
      final conceptsWithoutCardsCount = responseData['concepts_without_cards_count'] as int? ?? 0;
      final dueConceptIds = responseData['due_concept_ids'] as List<dynamic>?;
      final dueCardsCount = responseData['due_cards_count'] as int? ?? 0;
      final effectiveCardMode = responseData['effective_card_mode'] as String?;
      return {
        'success': true,
        'concepts': conceptsList.map((concept) => concept as Map<String, dynamic>).toList(),
        'native_language': nativeLang,
        'total_concepts_count': totalConceptsCount,
        'filtered_concepts_count': filteredConceptsCount,
        'concepts_with_both_languages_count': conceptsWithBothLanguagesCount,
        'concepts_without_cards_count': conceptsWithoutCardsCount,
        'due_concept_ids': dueConceptIds?.map((id) => id as int).toList(),
        'due_cards_count': dueCardsCount,
        if (effectiveCardMode != null) 'effective_card_mode': effectiveCardMode,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error getting new cards: ${e.toString()}',
      };
    }
  }

  /// Generate exercises from concepts using the backend API.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'exercises': List<Map<String, dynamic>> (if successful) - list of exercises
  /// - 'message': String (if error)
  static Future<Map<String, dynamic>> generateExercises({
    required List<Map<String, dynamic>> concepts,
    required String cardMode, // 'new' or 'learned'
    List<int>? dueConceptIds, // Optional list of due concept IDs
    String? lessonFlow, // Optional flow override (e.g. drawer_single)
  }) async {
    final requestBody = {
      'concepts': concepts,
      'card_mode': cardMode,
      if (dueConceptIds != null) 'due_concept_ids': dueConceptIds,
      if (lessonFlow != null && lessonFlow.isNotEmpty) 'lesson_flow': lessonFlow,
    };
    
    try {
      final responseData = await ApiClient().post('/lessons/generate-exercises', body: requestBody) as Map<String, dynamic>;
      final exercisesList = responseData['exercises'] as List<dynamic>;
      return {
        'success': true,
        'exercises': exercisesList.map((exercise) => exercise as Map<String, dynamic>).toList(),
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error generating exercises: ${e.toString()}',
      };
    }
  }
}

