import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/lesson_counts_summary.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

/// A new learner's first lesson starts by itself: the Learn tab opens a lesson of new cards
/// (A1.1 in pack order) instead of the hub. Once per user on this phone: whoever leaves it
/// gets the hub next time.
class FirstLesson {
  const FirstLesson._();

  static String _key(int userId) => 'first_lesson_started:$userId';

  /// The counts show only new cards: none learning, graduated or due, and some to learn.
  static bool isDue(LeitnerDistribution? counts) =>
      counts != null &&
      LessonCountsSummary.newCount(counts) > 0 &&
      LessonCountsSummary.learningCount(counts) == 0 &&
      LessonCountsSummary.graduatedCount(counts) == 0 &&
      LessonCountsSummary.dueCount(counts) == 0;

  /// True the first time for [userId], false after.
  static Future<bool> claim(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_key(userId)) == true) return false;
    await prefs.setBool(_key(userId), true);
    return true;
  }
}
