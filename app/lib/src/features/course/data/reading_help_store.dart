import 'package:shared_preferences/shared_preferences.dart';

/// Whether the learner switched the reading help (a card's texts in Latin letters under the
/// script) on or off on this device; null while they never did.
class ReadingHelpStore {
  const ReadingHelpStore();

  static const _key = 'course_reading_help';

  Future<bool?> read() async => (await SharedPreferences.getInstance()).getBool(_key);

  Future<void> write(bool on) async => (await SharedPreferences.getInstance()).setBool(_key, on);
}
