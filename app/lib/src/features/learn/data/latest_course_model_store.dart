import 'package:shared_preferences/shared_preferences.dart';

/// Per-user, per-language-pair: the newest course model the user said
/// "not now" to, so the Course tab asks once for every new model.
class LatestCourseModelStore {
  const LatestCourseModelStore();

  static String _key(int userId, String learning, String native) {
    return 'course_latest_declined:'
        '${userId}_'
        '${learning.trim().toLowerCase()}::'
        '${native.trim().toLowerCase()}';
  }

  Future<String?> declined({
    required int userId,
    required String learningLanguageCode,
    required String nativeLanguageCode,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(
      _key(userId, learningLanguageCode, nativeLanguageCode),
    );
  }

  Future<void> saveDeclined({
    required int userId,
    required String learningLanguageCode,
    required String nativeLanguageCode,
    required String latestModel,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(userId, learningLanguageCode, nativeLanguageCode),
      latestModel,
    );
  }
}
