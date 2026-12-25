import 'package:shared_preferences/shared_preferences.dart';

/// Keeps the Cards tab's views on the device, for every language: immersion or test (Words and
/// Rules), and what a symbol shows (Symbols, a SymbolsViewMode's name).
class CardsViewStore {
  const CardsViewStore();

  static const _key = 'cards_view_test';
  static const _symbolsKey = 'cards_view_symbols';

  Future<String?> loadSymbols() async {
    try {
      return (await SharedPreferences.getInstance()).getString(_symbolsKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSymbols(String name) async {
    try {
      await (await SharedPreferences.getInstance()).setString(_symbolsKey, name);
    } catch (_) {}
  }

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
