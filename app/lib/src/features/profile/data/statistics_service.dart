import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart'
    show ApiException, AuthenticationException;
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/filter_config.dart';

/// Service for fetching user statistics.
class StatisticsService {
  static final Map<String, Future<Map<String, dynamic>>> _leitnerInFlight = {};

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
    List<int>? topicIds,
    bool includeWithoutTopic = true,
    int? hasImages,
    int? hasAudio,
    int? isComplete,
    String? search,
    String?
        leitnerBins, // Comma-separated list of bin numbers, or null if all bins selected
    String?
        learningStatus, // Comma-separated list, or null if all statuses selected
  }) async {
    // Create FilterConfig from parameters
    final filterConfig = FilterConfig(
      userId: userId,
      visibleLanguages:
          visibleLanguageCodes != null && visibleLanguageCodes.isNotEmpty
              ? visibleLanguageCodes.join(',')
              : null,
      topicIds: topicIds == null
          ? null
          : (topicIds.isEmpty ? '' : topicIds.join(',')),
      includeWithoutTopic: includeWithoutTopic,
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
    List<int>? topicIds,
    List<int>? availableTopicIds,
    bool includeWithoutTopic = true,
    int? hasImages,
    int? hasAudio,
    int? isComplete,
    String? search,
    String?
        leitnerBins, // Comma-separated list of bin numbers, or null if all bins selected
    String?
        learningStatus, // Comma-separated list, or null if all statuses selected
    List<String>?
        learningScriptCodes, // Optional script-code list for lesson/script-level filtering
    String? cardKinds, // Comma-separated list, or null if all kinds selected
    String? wordTypes,
  }) async {
    // Create FilterConfig from parameters
    final filterConfig = FilterConfig(
      userId: userId,
      visibleLanguages: languageCode, // Single language for this endpoint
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
      learningStatus: learningStatus,
      learningScriptCodes: learningScriptCodes,
      cardKinds: cardKinds,
      wordTypes: wordTypes,
    );

    // Create request body
    final requestBody = {
      'filter_config': filterConfig.toJson(),
      'language_code': languageCode,
    };
    final inFlightKey = '$userId|$languageCode|${requestBody['filter_config']}';
    final existing = _leitnerInFlight[inFlightKey];
    if (existing != null) return existing;

    final Future<Map<String, dynamic>> task = () async {
      try {
        final data = await ApiClient().post(
            '/user-lemma-stats/leitner-distribution',
            body: requestBody) as Map<String, dynamic>;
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
    }();
    _leitnerInFlight[inFlightKey] = task;
    try {
      return await task;
    } finally {
      _leitnerInFlight.remove(inFlightKey);
    }
  }

  /// Get practice data per language per day.
  ///
  /// Returns a map with:
  /// - 'success': bool
  /// - 'data': PracticeDaily (if successful)
  /// - 'message': String (if error)
  ///
  /// Get practice daily statistics (time per language per day for the calendar).
  ///
  /// If [usePublicEndpoint] is true, uses the public endpoint (no auth required).
  static Future<Map<String, dynamic>> getPracticeDaily({
    required int userId,
    bool usePublicEndpoint = false,
    String metricType = 'time',

    /// Limit to last N days (reduces payload and speeds up the API). Default 365 for calendar.
    int? daysBack,
    List<String>? visibleLanguageCodes,
    List<int>? topicIds,
    bool includeWithoutTopic = true,
    int? hasImages,
    int? hasAudio,
    int? isComplete,
    String? search,
    String?
        leitnerBins, // Comma-separated list of bin numbers, or null if all bins selected
    String?
        learningStatus, // Comma-separated list, or null if all statuses selected
  }) async {
    // Create FilterConfig from parameters
    final filterConfig = FilterConfig(
      userId: userId,
      visibleLanguages:
          visibleLanguageCodes != null && visibleLanguageCodes.isNotEmpty
              ? visibleLanguageCodes.join(',')
              : null,
      topicIds: topicIds == null
          ? null
          : (topicIds.isEmpty ? '' : topicIds.join(',')),
      includeWithoutTopic: includeWithoutTopic,
      hasImages: hasImages,
      hasAudio: hasAudio,
      isComplete: isComplete,
      search: search,
      leitnerBins: leitnerBins,
      learningStatus: learningStatus,
    );

    // Create request body (days_back limits query/response size for long-time users)
    final requestBody = {
      'filter_config': filterConfig.toJson(),
      'metric_type': metricType,
      if (daysBack != null) 'days_back': daysBack,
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

  /// Delete the current user's lemma progress for [languageCode] only.
  static Future<Map<String, dynamic>> deleteLanguageProgress(
    String languageCode,
  ) async {
    try {
      final data = await ApiClient().delete(
        '/user-lemma-stats/progress/${Uri.encodeComponent(languageCode)}',
      ) as Map<String, dynamic>?;
      return {
        'success': true,
        'language_code': data?['language_code'] as String? ?? languageCode,
        'user_lemma_scripts_deleted':
            data?['user_lemma_scripts_deleted'] as int? ?? 0,
        'exercises_deleted': data?['exercises_deleted'] as int? ?? 0,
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
        'message': 'Error deleting language progress: ${e.toString()}',
      };
    }
  }

  /// Get per-language practiced (leitner_bin >= 1) user_lemma_script counts for the current user.
  ///
  /// Used to order learning-language pickers so the user's actively-learning languages
  /// appear first, sorted by activity descending.
  static Future<Map<String, int>> getLanguageActivity() async {
    try {
      final data = await ApiClient().get('/user-lemma-stats/language-activity')
          as Map<String, dynamic>;
      final raw = data['counts'] as Map<String, dynamic>? ?? const {};
      return raw.map((key, value) => MapEntry(key, (value as num).toInt()));
    } on ApiException {
      return const {};
    } catch (_) {
      return const {};
    }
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
    final path =
        '/lessons/recompute-srs?user_id=$userId${lemmaId != null ? '&lemma_id=$lemmaId' : ''}';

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
