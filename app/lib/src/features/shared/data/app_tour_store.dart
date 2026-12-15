import 'package:shared_preferences/shared_preferences.dart';

/// Remembers on this device which users already saw the first-run app tour.
class AppTourStore {
  static const _keyPrefix = 'app_tour_seen_v1_';

  Future<bool> hasSeen(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('$_keyPrefix$userId') ?? false;
  }

  Future<void> markSeen(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_keyPrefix$userId', true);
  }
}
