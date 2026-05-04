import 'package:shared_preferences/shared_preferences.dart';

/// Persists Cards hub flashcard stack (learning vs testing) per user and learning language.
class CardsFlashcardPrefsStore {
  static String _key(int userId, String learningLanguageCode) {
    final l = learningLanguageCode.trim().toLowerCase();
    return 'cards_flashcard_testing_${userId}_$l';
  }

  /// When [userId] or [learningLanguageCode] is missing, returns false.
  Future<bool> loadTestingMode({
    required int? userId,
    required String? learningLanguageCode,
  }) async {
    if (userId == null || learningLanguageCode == null) return false;
    final trimmed = learningLanguageCode.trim();
    if (trimmed.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(userId, trimmed)) ?? false;
  }

  Future<void> saveTestingMode({
    required int userId,
    required String learningLanguageCode,
    required bool testing,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(userId, learningLanguageCode), testing);
  }
}
