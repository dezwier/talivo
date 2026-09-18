import 'package:shared_preferences/shared_preferences.dart';

/// Persists completed course-path practice steps per language pair.
class CoursePracticeProgressStore {
  static String? pairKey({
    required String? learningLanguageCode,
    required String? nativeLanguageCode,
  }) {
    final learning = learningLanguageCode?.trim().toLowerCase() ?? '';
    final native = nativeLanguageCode?.trim().toLowerCase() ?? '';
    if (learning.isEmpty || native.isEmpty) return null;
    return '$learning::$native';
  }

  static ({String learning, String native})? splitPair(String? key) {
    if (key == null || key.isEmpty) return null;
    final parts = key.split('::');
    if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) return null;
    return (learning: parts[0], native: parts[1]);
  }

  /// Completions belong to the pair that opened the overlay. After a language
  /// switch the current pair no longer matches, so in-memory UI must not apply
  /// the write; the opened pair's prefs can still be updated.
  static bool shouldPersistCompletion({
    required String? openedPairKey,
    required String? currentLearningLanguageCode,
    required String? currentNativeLanguageCode,
  }) {
    if (openedPairKey == null || openedPairKey.isEmpty) return false;
    return openedPairKey ==
        pairKey(
          learningLanguageCode: currentLearningLanguageCode,
          nativeLanguageCode: currentNativeLanguageCode,
        );
  }

  static String _prefsKey(String learning, String native) {
    return 'course_practice_done:${pairKey(
      learningLanguageCode: learning,
      nativeLanguageCode: native,
    )}';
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
