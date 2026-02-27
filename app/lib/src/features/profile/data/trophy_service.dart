import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart' show ApiException, AuthenticationException;
import 'package:archipelago/src/features/profile/domain/trophy.dart';

/// Service for fetching user trophies.
class TrophyService {
  /// Get trophies for the authenticated user.
  static Future<List<Trophy>> getMyTrophies() async {
    try {
      final data = await ApiClient().get('/users/me/trophies') as Map<String, dynamic>;
      final list = data['trophies'] as List<dynamic>? ?? [];
      return list.map((e) => Trophy.fromJson(e as Map<String, dynamic>)).toList();
    } on AuthenticationException {
      rethrow;
    } on ApiException {
      rethrow;
    }
  }

  /// Get trophies for a user by id (public endpoint, for profile drawer).
  static Future<List<Trophy>> getTrophiesForUser(int userId) async {
    try {
      final data = await ApiClient().get(
        '/users/$userId/trophies',
        skipAuth: true,
      ) as Map<String, dynamic>;
      final list = data['trophies'] as List<dynamic>? ?? [];
      return list.map((e) => Trophy.fromJson(e as Map<String, dynamic>)).toList();
    } on ApiException {
      rethrow;
    }
  }
}
