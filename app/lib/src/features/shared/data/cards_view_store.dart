import 'package:shared_preferences/shared_preferences.dart';

/// Keeps the Cards tab's view (immersion or test) on the device, one for every mode and language.
class CardsViewStore {
  const CardsViewStore();

  static const _key = 'cards_view_test';

  /// False (immersion) until the test view was picked, or without a store (a test).
  Future<bool> loadTest() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_key) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> saveTest(bool test) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(_key, test);
    } catch (_) {}
  }
}
