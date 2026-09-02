import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/chat/domain/chat_cefr.dart';

/// Per-user, per-learning-language Talks CEFR override.
///
/// A missing value means Talks should follow the Course unlock level.
class TalksCefrPrefsStore {
  const TalksCefrPrefsStore();

  static String _key(int userId, String learningLanguageCode) =>
      'talks_cefr_override:'
      '${userId}_${learningLanguageCode.trim().toLowerCase()}';

  Future<String?> load({
    required int? userId,
    required String? learningLanguageCode,
  }) async {
    if (userId == null) return null;
    final learning = learningLanguageCode?.trim() ?? '';
    if (learning.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_key(userId, learning));
    if (value == null || !chatCefrLevels.contains(value)) return null;
    return value;
  }

  Future<void> save({
    required int userId,
    required String learningLanguageCode,
    required String? level,
  }) async {
    final learning = learningLanguageCode.trim();
    if (learning.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final key = _key(userId, learning);
    if (level == null || !chatCefrLevels.contains(level)) {
      await prefs.remove(key);
      return;
    }
    await prefs.setString(key, level);
  }
}
