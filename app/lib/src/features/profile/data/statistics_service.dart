import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart' show ApiException, AuthenticationException;
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/filter_config.dart';

/// Service for fetching user statistics.
class StatisticsService {
  /// Get language summary statistics (lemmas and exercises per language).
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'data': SummaryStats (if successful)
  /// - 'message': String (if error)
  /// 
  /// If [usePublicEndpoint] is true, uses the public endpoint (no auth required).
  static Future<Map<String, dynamic>> getLanguageSummaryStats({
    required int userId,
    bool usePublicEndpoint = false,
    List<String>? visibleLanguageCodes,
    bool includeLemmas = true,
    bool includePhrases = true,
    List<int>? topicIds,
    bool includeWithoutTopic = true,
    List<String>? levels,
    List<String>? partOfSpeech,
    int? hasImages,
    int? hasAudio,
    int? isComplete,
    String? search,
    String? leitnerBins, // Comma-separated list of bin numbers, or null if all bins selected
    String? learningStatus, // Comma-separated list, or null if all statuses selected
  }) async {
    // Create FilterConfig from parameters
    final filterConfig = FilterConfig(
      userId: userId,
      visibleLanguages: visibleLanguageCodes != null && visibleLanguageCodes.isNotEmpty 
          ? visibleLanguageCodes.join(',') 
          : null,
      includeLemmas: includeLemmas,
      includePhrases: includePhrases,
      topicIds: topicIds != null && topicIds.isNotEmpty ? topicIds.join(',') : null,
      includeWithoutTopic: includeWithoutTopic,
      levels: levels != null && levels.isNotEmpty ? levels.join(',') : null,
      partOfSpeech: partOfSpeech != null && partOfSpeech.isNotEmpty ? partOfSpeech.join(',') : null,
      hasImages: hasImages,
      hasAudio: hasAudio,
      isComplete: isComplete,
      search: search,
      leitnerBins: leitnerBins,
      learningStatus: learningStatus,
    );
    
    // Create request body
    final requestBody = {
      'filter_config': filterConfig.toJson(),
    };
    
    final path = usePublicEndpoint
        ? '/user-lemma-stats/public/$userId/summary'
        : '/user-lemma-stats/summary';
    
    try {
      final data = await ApiClient().post(
        path,
        body: requestBody,
        skipAuth: usePublicEndpoint,
      ) as Map<String, dynamic>;
      return {
        'success': true,
        'data': SummaryStats.fromJson(data),
      };
    } on AuthenticationException {
      return {
        'success': false,
        'message': 'Authentication required. Please log in again.',
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error fetching summary statistics: ${e.toString()}',
      };
    }
  }

  /// Get Leitner bin distribution for a specific language.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'data': LeitnerDistribution (if successful)
  /// - 'message': String (if error)
  static Future<Map<String, dynamic>> getLeitnerDistribution({
    required int userId,
    required String languageCode,
    bool includeLemmas = true,
    bool includePhrases = true,
    List<int>? topicIds,
    bool includeWithoutTopic = true,
    List<String>? levels,
    List<String>? partOfSpeech,
    int? hasImages,
    int? hasAudio,
    int? isComplete,
    String? search,
    String? leitnerBins, // Comma-separated list of bin numbers, or null if all bins selected
    String? learningStatus, // Comma-separated list, or null if all statuses selected
  }) async {
    // Create FilterConfig from parameters
    final filterConfig = FilterConfig(
      userId: userId,
      visibleLanguages: languageCode, // Single language for this endpoint
      includeLemmas: includeLemmas,
      includePhrases: includePhrases,
      topicIds: topicIds != null && topicIds.isNotEmpty ? topicIds.join(',') : null,
      includeWithoutTopic: includeWithoutTopic,
      levels: levels != null && levels.isNotEmpty ? levels.join(',') : null,
      partOfSpeech: partOfSpeech != null && partOfSpeech.isNotEmpty ? partOfSpeech.join(',') : null,
      hasImages: hasImages,
      hasAudio: hasAudio,
      isComplete: isComplete,
      search: search,
      leitnerBins: leitnerBins,
      learningStatus: learningStatus,
    );
    
    // Create request body
    final requestBody = {
      'filter_config': filterConfig.toJson(),
      'language_code': languageCode,
    };
    
    try {
      final data = await ApiClient().post('/user-lemma-stats/leitner-distribution', body: requestBody) as Map<String, dynamic>;
      return {
        'success': true,
        'data': LeitnerDistribution.fromJson(data),
      };
    } on AuthenticationException {
      return {
        'success': false,
        'message': 'Authentication required. Please log in again.',
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error fetching Leitner distribution: ${e.toString()}',
      };
    }
  }

  /// Get practice data per language per day.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'data': PracticeDaily (if successful)
  /// - 'message': String (if error)
  /// 
  /// metricType: 'exercises', 'lessons', 'lemmas', 'time', or 'words'
  /// cumulative: If true, show cumulative counts (running totals)
  /// Get practice daily statistics.
  /// 
  /// If [usePublicEndpoint] is true, uses the public endpoint (no auth required).
  static Future<Map<String, dynamic>> getPracticeDaily({
    required int userId,
    bool usePublicEndpoint = false,
    String metricType = 'exercises',
    bool cumulative = false,
    List<String>? visibleLanguageCodes,
    bool includeLemmas = true,
    bool includePhrases = true,
    List<int>? topicIds,
    bool includeWithoutTopic = true,
    List<String>? levels,
    List<String>? partOfSpeech,
    int? hasImages,
    int? hasAudio,
    int? isComplete,
    String? search,
    String? leitnerBins, // Comma-separated list of bin numbers, or null if all bins selected
    String? learningStatus, // Comma-separated list, or null if all statuses selected
  }) async {
    // Create FilterConfig from parameters
    final filterConfig = FilterConfig(
      userId: userId,
      visibleLanguages: visibleLanguageCodes != null && visibleLanguageCodes.isNotEmpty 
          ? visibleLanguageCodes.join(',') 
          : null,
      includeLemmas: includeLemmas,
      includePhrases: includePhrases,
      topicIds: topicIds != null && topicIds.isNotEmpty ? topicIds.join(',') : null,
      includeWithoutTopic: includeWithoutTopic,
      levels: levels != null && levels.isNotEmpty ? levels.join(',') : null,
      partOfSpeech: partOfSpeech != null && partOfSpeech.isNotEmpty ? partOfSpeech.join(',') : null,
      hasImages: hasImages,
      hasAudio: hasAudio,
      isComplete: isComplete,
      search: search,
      leitnerBins: leitnerBins,
      learningStatus: learningStatus,
    );
    
    // Create request body
    final requestBody = {
      'filter_config': filterConfig.toJson(),
      'metric_type': metricType,
      'cumulative': cumulative,
    };
    
    final path = usePublicEndpoint
        ? '/user-lemma-stats/public/$userId/exercises-daily'
        : '/user-lemma-stats/exercises-daily';
    
    try {
      final data = await ApiClient().post(
        path,
        body: requestBody,
        skipAuth: usePublicEndpoint,
      ) as Map<String, dynamic>;
      return {
        'success': true,
        'data': PracticeDaily.fromJson(data),
      };
    } on AuthenticationException {
      return {
        'success': false,
        'message': 'Authentication required. Please log in again.',
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error fetching practice daily: ${e.toString()}',
      };
    }
  }

  /// Get exercises per language per day (backward compatibility).
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'data': ExercisesDaily (if successful)
  /// - 'message': String (if error)
  @Deprecated('Use getPracticeDaily with metricType: "exercises" instead')
  static Future<Map<String, dynamic>> getExercisesDaily({
    required int userId,
    List<String>? visibleLanguageCodes,
    bool includeLemmas = true,
    bool includePhrases = true,
    List<int>? topicIds,
    bool includeWithoutTopic = true,
    List<String>? levels,
    List<String>? partOfSpeech,
    int? hasImages,
    int? hasAudio,
    int? isComplete,
    String? search,
  }) async {
    return getPracticeDaily(
      userId: userId,
      metricType: 'exercises',
      visibleLanguageCodes: visibleLanguageCodes,
      includeLemmas: includeLemmas,
      includePhrases: includePhrases,
      topicIds: topicIds,
      includeWithoutTopic: includeWithoutTopic,
      levels: levels,
      partOfSpeech: partOfSpeech,
      hasImages: hasImages,
      hasAudio: hasAudio,
      isComplete: isComplete,
      search: search,
    );
  }

  /// Recompute SRS for all user lemmas or a specific lemma.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'updated_count': int (if successful)
  static Future<Map<String, dynamic>> recomputeSRS({
    required int userId,
    int? lemmaId,
  }) async {
    final path = '/lessons/recompute-srs?user_id=$userId${lemmaId != null ? '&lemma_id=$lemmaId' : ''}';
    
    try {
      final data = await ApiClient().post(path) as Map<String, dynamic>;
      return {
        'success': true,
        'message': data['message'] as String? ?? 'Successfully recomputed SRS',
        'updated_count': data['updated_count'] as int? ?? 0,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error recomputing SRS: ${e.toString()}',
      };
    }
  }
}

