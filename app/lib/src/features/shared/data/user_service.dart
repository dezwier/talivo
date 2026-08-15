import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/common_widgets/time_frame_selector.dart';
import 'package:archipelago/src/features/community/domain/leaderboard_entry.dart';

class UserService {
  static Future<User?> getUserById(int userId) async {
    try {
      final data =
          await ApiClient().get('/users/$userId') as Map<String, dynamic>;
      return User.fromJson(data);
    } on ApiException {
      return null;
    } catch (_) {
      return null;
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
          .map((entryJson) =>
              LeaderboardEntry.fromJson(entryJson as Map<String, dynamic>))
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
          .map((entryJson) =>
              LeaderboardEntry.fromJson(entryJson as Map<String, dynamic>))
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
          .map((entryJson) =>
              LeaderboardEntry.fromJson(entryJson as Map<String, dynamic>))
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

  /// Get leaderboard for graduated cards (at/above configured graduation bin).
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
          .map((entryJson) =>
              LeaderboardEntry.fromJson(entryJson as Map<String, dynamic>))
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
