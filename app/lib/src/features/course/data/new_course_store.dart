import 'package:shared_preferences/shared_preferences.dart';

/// Which new courses the learner was told about on this device: the message shows once for each.
class NewCourseStore {
  NewCourseStore._();

  static String _key(int userId, String native, String learning, int generation) =>
      'new_course_shown_${userId}_${native}_${learning}_$generation';

  static Future<bool> wasShown({
    required int userId,
    required String native,
    required String learning,
    required int generation,
  }) async =>
      (await SharedPreferences.getInstance()).getBool(_key(userId, native, learning, generation)) ?? false;

  static Future<void> markShown({
    required int userId,
    required String native,
    required String learning,
    required int generation,
  }) async =>
      (await SharedPreferences.getInstance()).setBool(_key(userId, native, learning, generation), true);
}
