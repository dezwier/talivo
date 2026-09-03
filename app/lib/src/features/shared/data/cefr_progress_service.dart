import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart' show ApiException;
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';

/// Fetches the vocabulary / theory / communication CEFR tracks.
class CefrProgressService {
  /// Tracks for the authenticated user.
  ///
  /// Omit [languageCode] to use the user's learning language.
  static Future<CefrProgress> getMyProgress({String? languageCode}) async {
    final code = languageCode?.trim();
    final path = code == null || code.isEmpty
        ? '/cefr-progress'
        : '/cefr-progress?language_code=${Uri.encodeQueryComponent(code)}';
    final data = await ApiClient().get(path) as Map<String, dynamic>;
    return CefrProgress.fromJson(data);
  }

  /// Tracks for another user's learning language (community profile).
  static Future<CefrProgress> getProgressForUser(int userId) async {
    try {
      final data = await ApiClient().get(
        '/cefr-progress/public/$userId',
        skipAuth: true,
      ) as Map<String, dynamic>;
      return CefrProgress.fromJson(data);
    } on ApiException {
      rethrow;
    }
  }
}
