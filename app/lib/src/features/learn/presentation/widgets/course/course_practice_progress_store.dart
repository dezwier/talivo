import 'package:shared_preferences/shared_preferences.dart';

/// Persists completed course-path practice steps per language pair.
class CoursePracticeProgressStore {
  static String _prefsKey(String learning, String native) {
    return 'course_practice_done:'
        '${learning.trim().toLowerCase()}::${native.trim().toLowerCase()}';
  }

  static Future<Set<String>> load({
    required String? learningLanguageCode,
    required String? nativeLanguageCode,
  }) async {
    final learning = learningLanguageCode?.trim() ?? '';
    final native = nativeLanguageCode?.trim() ?? '';
    if (learning.isEmpty || native.isEmpty) return {};
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_prefsKey(learning, native))?.toSet() ?? {};
  }

  static Future<void> save({
    required String learningLanguageCode,
    required String nativeLanguageCode,
    required Set<String> keys,
  }) async {
    final learning = learningLanguageCode.trim();
    final native = nativeLanguageCode.trim();
    if (learning.isEmpty || native.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final sorted = keys.toList()..sort();
    await prefs.setStringList(_prefsKey(learning, native), sorted);
  }
}
