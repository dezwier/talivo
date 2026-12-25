import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/streaks.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/domain/time_frame.dart';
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
  /// A user's streaks: their own (signed in) or, with [public], anyone's.
  static Future<Streaks> getStreaks(int userId, {bool public = false}) async => Streaks.fromJson(
      await ApiClient().get(public ? '/users/$userId/streaks' : '/users/me/streaks') as Map<String, dynamic>);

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

  /// Unique words on learning and graduated cards practiced in the period; for [subject] Symbols
  /// or Rules, the cards themselves.
  static Future<Map<String, dynamic>> getLearningWordsLeaderboard(
    TimeFrame timeFrame,
    int page, {
    List<String>? languageCodes,
    StudyMode subject = StudyMode.vocabulary,
    int pageSize = 10,
    int periodOffset = 0,
    int? offset,
    int? limit,
  }) {
    return _getLeaderboard(
      '/users/leaderboard/learning-words',
      timeFrame,
      page,
      languageCodes: languageCodes,
      subject: subject,
      pageSize: pageSize,
      periodOffset: periodOffset,
      offset: offset,
      limit: limit,
    );
  }

  /// Unique words on cards that graduated in the period; for [subject] Symbols or Rules, the cards.
  static Future<Map<String, dynamic>> getGraduatedWordsLeaderboard(
    TimeFrame timeFrame,
    int page, {
    List<String>? languageCodes,
    StudyMode subject = StudyMode.vocabulary,
    int pageSize = 10,
    int periodOffset = 0,
    int? offset,
    int? limit,
  }) {
    return _getLeaderboard(
      '/users/leaderboard/graduated-words',
      timeFrame,
      page,
      languageCodes: languageCodes,
      subject: subject,
      pageSize: pageSize,
      periodOffset: periodOffset,
      offset: offset,
      limit: limit,
    );
  }

  static Future<Map<String, dynamic>> _getLeaderboard(
    String path,
    TimeFrame timeFrame,
    int page, {
    List<String>? languageCodes,
    StudyMode subject = StudyMode.vocabulary,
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
      // Words is the API's default: left out, so an older API ranks words as before.
      if (subject != StudyMode.vocabulary) queryParams['subject'] = subject.subject;

      final data = await ApiClient().get(
        path,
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
}
