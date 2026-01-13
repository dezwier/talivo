import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/common_widgets/time_frame_selector.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_leaderboard_item.dart';

/// User with statistics for leaderboard display
class UserWithStats {
  final User user;
  final String? topLanguage; // Language code with most words
  final int topLanguageLemmaCount;
  final int topLanguageWordsCount;
  final int totalWordsLearned;
  final List<UserLanguageStat> languageStats;

  UserWithStats({
    required this.user,
    this.topLanguage,
    this.topLanguageLemmaCount = 0,
    this.topLanguageWordsCount = 0,
    this.totalWordsLearned = 0,
    this.languageStats = const [],
  });

  factory UserWithStats.fromJson(Map<String, dynamic> json) {
    final userJson = json['user'] as Map<String, dynamic>;
    final languageStatsJson = json['language_stats'] as List<dynamic>? ?? [];
    
    return UserWithStats(
      user: User.fromJson(userJson),
      topLanguage: json['top_language'] as String?,
      topLanguageLemmaCount: json['top_language_lemma_count'] as int? ?? 0,
      topLanguageWordsCount: json['top_language_words_count'] as int? ?? 0,
      totalWordsLearned: json['total_words_learned'] as int? ?? 0,
      languageStats: languageStatsJson
          .map((stat) => UserLanguageStat.fromJson(stat as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Statistics for a user's language
class UserLanguageStat {
  final String languageCode;
  final int lemmaCount;
  final int uniqueWordsCount;

  UserLanguageStat({
    required this.languageCode,
    required this.lemmaCount,
    required this.uniqueWordsCount,
  });

  factory UserLanguageStat.fromJson(Map<String, dynamic> json) {
    return UserLanguageStat(
      languageCode: json['language_code'] as String,
      lemmaCount: json['lemma_count'] as int? ?? 0,
      uniqueWordsCount: json['unique_words_count'] as int? ?? 0,
    );
  }
}

class UserService {
  /// Get all users with their statistics, sorted by total words learned.
  /// Returns a map with 'success' boolean and either 'users' list or 'message' error.
  static Future<Map<String, dynamic>> getAllUsers() async {
    final uri = Uri.parse('${ApiConfig.apiBaseUrl}/users');
    
    try {
      // Users endpoint doesn't require authentication (public leaderboard)
      final headers = ApiConfig.getDefaultHeaders();
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final usersList = data['users'] as List<dynamic>;
        final users = usersList
            .map((userJson) => UserWithStats.fromJson(userJson as Map<String, dynamic>))
            .toList();
        
        return {
          'success': true,
          'users': users,
        };
      } else {
        String errorMessage = 'Failed to load users';
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage = errorData['detail'] as String? ?? errorMessage;
        } catch (_) {
          errorMessage = 'Server returned status ${response.statusCode}';
        }
        return {
          'success': false,
          'message': errorMessage,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Get paginated list of all users.
  /// Returns a map with 'success' boolean and either 'entries' list with pagination info or 'message' error.
  static Future<Map<String, dynamic>> getAllUsersList(
    int page,
  ) async {
    final queryParams = {
      'page': page.toString(),
      'page_size': '5',
    };
    final uri = Uri.parse('${ApiConfig.apiBaseUrl}/users/list').replace(
      queryParameters: queryParams,
    );
    
    try {
      final headers = ApiConfig.getDefaultHeaders();
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final entriesList = data['entries'] as List<dynamic>;
        final entries = entriesList
            .map((entryJson) => LeaderboardEntry.fromJson(entryJson as Map<String, dynamic>))
            .toList();
        
        return {
          'success': true,
          'entries': entries,
          'total': data['total'] as int? ?? 0,
          'page': data['page'] as int? ?? 1,
          'page_size': data['page_size'] as int? ?? 5,
          'total_pages': data['total_pages'] as int? ?? 0,
        };
      } else {
        String errorMessage = 'Failed to load users';
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage = errorData['detail'] as String? ?? errorMessage;
        } catch (_) {
          errorMessage = 'Server returned status ${response.statusCode}';
        }
        return {
          'success': false,
          'message': errorMessage,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Get leaderboard for cards made.
  /// Returns a map with 'success' boolean and either 'entries' list with pagination info or 'message' error.
  static Future<Map<String, dynamic>> getCardsMadeLeaderboard(
    TimeFrame timeFrame,
    int page, {
    List<String>? languageCodes,
  }) async {
    final queryParams = {
      'time_frame': timeFrame.apiValue,
      'page': page.toString(),
      'page_size': '5',
    };
    if (languageCodes != null && languageCodes.isNotEmpty) {
      queryParams['language_codes'] = languageCodes.join(',');
    }
    final uri = Uri.parse('${ApiConfig.apiBaseUrl}/users/leaderboard/cards-made').replace(
      queryParameters: queryParams,
    );
    
    try {
      final headers = ApiConfig.getDefaultHeaders();
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final entriesList = data['entries'] as List<dynamic>;
        final entries = entriesList
            .map((entryJson) => LeaderboardEntry.fromJson(entryJson as Map<String, dynamic>))
            .toList();
        
        return {
          'success': true,
          'entries': entries,
          'total': data['total'] as int? ?? 0,
          'page': data['page'] as int? ?? 1,
          'page_size': data['page_size'] as int? ?? 5,
          'total_pages': data['total_pages'] as int? ?? 0,
        };
      } else {
        String errorMessage = 'Failed to load cards made leaderboard';
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage = errorData['detail'] as String? ?? errorMessage;
        } catch (_) {
          errorMessage = 'Server returned status ${response.statusCode}';
        }
        return {
          'success': false,
          'message': errorMessage,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Get leaderboard for words learned.
  /// Returns a map with 'success' boolean and either 'entries' list with pagination info or 'message' error.
  static Future<Map<String, dynamic>> getWordsLearnedLeaderboard(
    TimeFrame timeFrame,
    int page, {
    List<String>? languageCodes,
  }) async {
    final queryParams = {
      'time_frame': timeFrame.apiValue,
      'page': page.toString(),
      'page_size': '5',
    };
    if (languageCodes != null && languageCodes.isNotEmpty) {
      queryParams['language_codes'] = languageCodes.join(',');
    }
    final uri = Uri.parse('${ApiConfig.apiBaseUrl}/users/leaderboard/words-learned').replace(
      queryParameters: queryParams,
    );
    
    try {
      final headers = ApiConfig.getDefaultHeaders();
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final entriesList = data['entries'] as List<dynamic>;
        final entries = entriesList
            .map((entryJson) => LeaderboardEntry.fromJson(entryJson as Map<String, dynamic>))
            .toList();
        
        return {
          'success': true,
          'entries': entries,
          'total': data['total'] as int? ?? 0,
          'page': data['page'] as int? ?? 1,
          'page_size': data['page_size'] as int? ?? 5,
          'total_pages': data['total_pages'] as int? ?? 0,
        };
      } else {
        String errorMessage = 'Failed to load words learned leaderboard';
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage = errorData['detail'] as String? ?? errorMessage;
        } catch (_) {
          errorMessage = 'Server returned status ${response.statusCode}';
        }
        return {
          'success': false,
          'message': errorMessage,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }
}

