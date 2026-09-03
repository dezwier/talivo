import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_practice_filter.dart';

/// Per-user, per-language-pair hub-practice article filter.
class CoursePracticeFilterStore {
  const CoursePracticeFilterStore();

  static String _key(int userId, String learning, String native) {
    return 'course_practice_filter:'
        '${userId}_'
        '${learning.trim().toLowerCase()}::'
        '${native.trim().toLowerCase()}';
  }

  Future<CoursePracticeFilter> load({
    required int? userId,
    required String? learningLanguageCode,
    required String? nativeLanguageCode,
  }) async {
    if (userId == null) return CoursePracticeFilter.empty;
    final learning = learningLanguageCode?.trim() ?? '';
    final native = nativeLanguageCode?.trim() ?? '';
    if (learning.isEmpty || native.isEmpty) return CoursePracticeFilter.empty;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId, learning, native));
    if (raw == null || raw.isEmpty) return CoursePracticeFilter.empty;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return CoursePracticeFilter.fromJson(decoded);
      }
      if (decoded is Map) {
        return CoursePracticeFilter.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
    return CoursePracticeFilter.empty;
  }

  Future<void> save({
    required int userId,
    required String learningLanguageCode,
    required String nativeLanguageCode,
    required CoursePracticeFilter filter,
  }) async {
    final learning = learningLanguageCode.trim();
    final native = nativeLanguageCode.trim();
    if (learning.isEmpty || native.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final key = _key(userId, learning, native);
    if (filter == CoursePracticeFilter.empty) {
      await prefs.remove(key);
      return;
    }
    await prefs.setString(key, jsonEncode(filter.toJson()));
  }
}
