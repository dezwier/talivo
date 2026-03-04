import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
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
    try {
      // Users endpoint doesn't require authentication (public leaderboard)
      final data = await ApiClient().get('/users') as Map<String, dynamic>;
      final usersList = data['users'] as List<dynamic>;
      final users = usersList
          .map((userJson) => UserWithStats.fromJson(userJson as Map<String, dynamic>))
          .toList();
      
      return {
        'success': true,
        'users': users,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Get paginated list of all users.
  /// When [offset] and [limit] are provided, they override page/pageSize for show-more pagination.
  static Future<Map<String, dynamic>> getAllUsersList(
    int page, {
    int pageSize = 5,
    int? offset,
    int? limit,
  }) async {
    try {
      final queryParams = <String, String>{
        'page': page.toString(),
        'page_size': pageSize.toString(),
      };
      if (offset != null && limit != null) {
        queryParams['offset'] = offset.toString();
        queryParams['limit'] = limit.toString();
      }
      final data = await ApiClient().get(
        '/users/list',
        queryParameters: queryParams,
      ) as Map<String, dynamic>;
      final entriesList = data['entries'] as List<dynamic>;
      final entries = entriesList
          .map((entryJson) => LeaderboardEntry.fromJson(entryJson as Map<String, dynamic>))
          .toList();
      
      return {
        'success': true,
        'entries': entries,
        'total': data['total'] as int? ?? 0,
        'page': data['page'] as int? ?? 1,
        'page_size': data['page_size'] as int? ?? pageSize,
        'total_pages': data['total_pages'] as int? ?? 0,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Get leaderboard for cards made.
  /// When [offset] and [limit] are provided, use them for show-more pagination.
  /// [periodOffset]: 0 = current period, -1 = previous, -2 = two ago, etc.
  static Future<Map<String, dynamic>> getCardsMadeLeaderboard(
    TimeFrame timeFrame,
    int page, {
    List<String>? languageCodes,
    int pageSize = 10,
    int periodOffset = 0,
    int? offset,
    int? limit,
  }) async {
    try {
      final queryParams = <String, String>{
        'time_frame': timeFrame.apiValue,
        'period_offset': periodOffset.toString(),
        'page': page.toString(),
        'page_size': pageSize.toString(),
      };
      if (offset != null && limit != null) {
        queryParams['offset'] = offset.toString();
        queryParams['limit'] = limit.toString();
      }
      if (languageCodes != null && languageCodes.isNotEmpty) {
        queryParams['language_codes'] = languageCodes.join(',');
      }
      
      final data = await ApiClient().get(
        '/users/leaderboard/cards-made',
        queryParameters: queryParams,
      ) as Map<String, dynamic>;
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
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Get leaderboard for words learned.
  /// When [offset] and [limit] are provided, use them for show-more pagination.
  /// [periodOffset]: 0 = current period, -1 = previous, -2 = two ago, etc.
  static Future<Map<String, dynamic>> getWordsLearnedLeaderboard(
    TimeFrame timeFrame,
    int page, {
    List<String>? languageCodes,
    int pageSize = 10,
    int periodOffset = 0,
    int? offset,
    int? limit,
  }) async {
    try {
      final queryParams = <String, String>{
        'time_frame': timeFrame.apiValue,
        'period_offset': periodOffset.toString(),
        'page': page.toString(),
        'page_size': pageSize.toString(),
      };
      if (offset != null && limit != null) {
        queryParams['offset'] = offset.toString();
        queryParams['limit'] = limit.toString();
      }
      if (languageCodes != null && languageCodes.isNotEmpty) {
        queryParams['language_codes'] = languageCodes.join(',');
      }
      
      final data = await ApiClient().get(
        '/users/leaderboard/words-learned',
        queryParameters: queryParams,
      ) as Map<String, dynamic>;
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
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Get leaderboard for cards learned.
  /// When [offset] and [limit] are provided, use them for show-more pagination.
  /// [periodOffset]: 0 = current period, -1 = previous, -2 = two ago, etc.
  static Future<Map<String, dynamic>> getCardsLearnedLeaderboard(
    TimeFrame timeFrame,
    int page, {
    List<String>? languageCodes,
    int pageSize = 10,
    int periodOffset = 0,
    int? offset,
    int? limit,
  }) async {
    try {
      final queryParams = <String, String>{
        'time_frame': timeFrame.apiValue,
        'period_offset': periodOffset.toString(),
        'page': page.toString(),
        'page_size': pageSize.toString(),
      };
      if (offset != null && limit != null) {
        queryParams['offset'] = offset.toString();
        queryParams['limit'] = limit.toString();
      }
      if (languageCodes != null && languageCodes.isNotEmpty) {
        queryParams['language_codes'] = languageCodes.join(',');
      }

      final data = await ApiClient().get(
        '/users/leaderboard/cards-learned',
        queryParameters: queryParams,
      ) as Map<String, dynamic>;
      final entriesList = data['entries'] as List<dynamic>;
      final entries = entriesList
          .map((entryJson) => LeaderboardEntry.fromJson(entryJson as Map<String, dynamic>))
          .toList();

      return {
        'success': true,
        'entries': entries,
        'total': data['total'] as int? ?? 0,
        'page': data['page'] as int? ?? 1,
        'page_size': data['page_size'] as int? ?? 3,
        'total_pages': data['total_pages'] as int? ?? 0,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Get leaderboard for graduated (cards with leitner_bin >= 10).
  /// When [offset] and [limit] are provided, use them for show-more pagination.
  /// [periodOffset]: 0 = current period, -1 = previous, -2 = two ago, etc.
  static Future<Map<String, dynamic>> getGraduatedLeaderboard(
    TimeFrame timeFrame,
    int page, {
    List<String>? languageCodes,
    int pageSize = 10,
    int periodOffset = 0,
    int? offset,
    int? limit,
  }) async {
    try {
      final queryParams = <String, String>{
        'time_frame': timeFrame.apiValue,
        'period_offset': periodOffset.toString(),
        'page': page.toString(),
        'page_size': pageSize.toString(),
      };
      if (offset != null && limit != null) {
        queryParams['offset'] = offset.toString();
        queryParams['limit'] = limit.toString();
      }
      if (languageCodes != null && languageCodes.isNotEmpty) {
        queryParams['language_codes'] = languageCodes.join(',');
      }

      final data = await ApiClient().get(
        '/users/leaderboard/graduated',
        queryParameters: queryParams,
      ) as Map<String, dynamic>;
      final entriesList = data['entries'] as List<dynamic>;
      final entries = entriesList
          .map((entryJson) => LeaderboardEntry.fromJson(entryJson as Map<String, dynamic>))
          .toList();

      return {
        'success': true,
        'entries': entries,
        'total': data['total'] as int? ?? 0,
        'page': data['page'] as int? ?? 1,
        'page_size': data['page_size'] as int? ?? 3,
        'total_pages': data['total_pages'] as int? ?? 0,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }
}

