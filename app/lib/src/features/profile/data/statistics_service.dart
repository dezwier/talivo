import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:archipelago/src/constants/api_config.dart';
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
    
    final url = usePublicEndpoint
        ? Uri.parse('${ApiConfig.apiBaseUrl}/user-lemma-stats/public/$userId/summary')
        : Uri.parse('${ApiConfig.apiBaseUrl}/user-lemma-stats/summary');
    
    try {
      final headers = usePublicEndpoint
          ? ApiConfig.getDefaultHeaders()
          : await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'data': SummaryStats.fromJson(data),
        };
      } else if (response.statusCode == 401) {
        // Authentication error - token might be missing or invalid
        print('DEBUG: Received 401 Unauthorized from statistics endpoint');
        print('DEBUG: Response body: ${response.body}');
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          final detail = errorData['detail'] as String?;
          if (detail != null) {
            print('DEBUG: Error detail from backend: $detail');
          }
        } catch (_) {
          // Ignore JSON parse errors
        }
        return {
          'success': false,
          'message': 'Authentication required. Please log in again.',
        };
      } else {
        try {
          final error = jsonDecode(response.body) as Map<String, dynamic>;
          return {
            'success': false,
            'message': error['detail'] as String? ?? 'Failed to fetch summary statistics',
          };
        } catch (_) {
          return {
            'success': false,
            'message': 'Failed to fetch summary statistics: ${response.statusCode}',
          };
        }
      }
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
    
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/user-lemma-stats/leitner-distribution');
    
    try {
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'data': LeitnerDistribution.fromJson(data),
        };
      } else if (response.statusCode == 401) {
        // Authentication error - token might be missing or invalid
        return {
          'success': false,
          'message': 'Authentication required. Please log in again.',
        };
      } else {
        try {
          final error = jsonDecode(response.body) as Map<String, dynamic>;
          return {
            'success': false,
            'message': error['detail'] as String? ?? 'Failed to fetch Leitner distribution',
          };
        } catch (_) {
          return {
            'success': false,
            'message': 'Failed to fetch Leitner distribution: ${response.statusCode}',
          };
        }
      }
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
    
    final url = usePublicEndpoint
        ? Uri.parse('${ApiConfig.apiBaseUrl}/user-lemma-stats/public/$userId/exercises-daily')
        : Uri.parse('${ApiConfig.apiBaseUrl}/user-lemma-stats/exercises-daily');
    
    try {
      final headers = usePublicEndpoint
          ? ApiConfig.getDefaultHeaders()
          : await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'data': PracticeDaily.fromJson(data),
        };
      } else if (response.statusCode == 401) {
        // Authentication error - token might be missing or invalid
        return {
          'success': false,
          'message': 'Authentication required. Please log in again.',
        };
      } else {
        try {
          final error = jsonDecode(response.body) as Map<String, dynamic>;
          return {
            'success': false,
            'message': error['detail'] as String? ?? 'Failed to fetch practice daily',
          };
        } catch (_) {
          return {
            'success': false,
            'message': 'Failed to fetch practice daily: ${response.statusCode}',
          };
        }
      }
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
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/lessons/recompute-srs?user_id=$userId${lemmaId != null ? '&lemma_id=$lemmaId' : ''}');
    
    try {
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'message': data['message'] as String? ?? 'Successfully recomputed SRS',
          'updated_count': data['updated_count'] as int? ?? 0,
        };
      } else {
        try {
          final error = jsonDecode(response.body) as Map<String, dynamic>;
          return {
            'success': false,
            'message': error['detail'] as String? ?? 'Failed to recompute SRS',
          };
        } catch (_) {
          return {
            'success': false,
            'message': 'Failed to recompute SRS: ${response.statusCode}',
          };
        }
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Error recomputing SRS: ${e.toString()}',
      };
    }
  }
}

