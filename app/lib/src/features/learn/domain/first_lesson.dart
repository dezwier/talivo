import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/lesson_counts_summary.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

/// A new learner's first lesson starts by itself: the Learn tab opens a lesson of new cards
/// (A1.1 in pack order) instead of the hub. Once per user on this phone: whoever leaves it
/// gets the hub next time.
class FirstLesson {
  const FirstLesson._();

  static String _key(int userId) => 'first_lesson_started:$userId';
  static String _tipsKey(int userId) => 'first_lesson_tips:$userId';
  static bool _introPending = false;

  /// The counts show only new cards: none learning, graduated or due, and some to learn.
  static bool isDue(LeitnerDistribution? counts) =>
      counts != null &&
      LessonCountsSummary.newCount(counts) > 0 &&
      LessonCountsSummary.learningCount(counts) == 0 &&
      LessonCountsSummary.graduatedCount(counts) == 0 &&
      LessonCountsSummary.dueCount(counts) == 0;

  /// The learner has cards learning or graduated: a lesson is behind them.
  static bool hasStarted(LeitnerDistribution? counts) =>
      LessonCountsSummary.learningCount(counts) > 0 ||
      LessonCountsSummary.graduatedCount(counts) > 0;

  /// True the first time for [userId], false after.
  static Future<bool> claim(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_key(userId)) == true) return false;
    await prefs.setBool(_key(userId), true);
    return true;
  }

  /// The hub's tips, after the first lesson: true once, and only for a learner whose first
  /// lesson started by itself ([claim]).
  static Future<bool> claimTips(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_key(userId)) != true ||
        prefs.getBool(_tipsKey(userId)) == true) {
      return false;
    }
    await prefs.setBool(_tipsKey(userId), true);
    return true;
  }

  /// The lesson about to start is the first: its first card says what is coming.
  static void markIntro() => _introPending = true;

  /// True once after [markIntro].
  static bool takeIntro() {
    final pending = _introPending;
    _introPending = false;
    return pending;
  }
}
