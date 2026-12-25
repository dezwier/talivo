import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, on the device, which learning languages a user has opened the Words cards of.
/// The first time (onboarding, or a language new to them) the cards stand in course order, and
/// stay so until the app is started again; any time after they start in a random order.
class WordsFirstOpenStore {
  const WordsFirstOpenStore();

  /// The pairs first opened since the app started: still "the first time".
  static final Set<String> _firstThisRun = <String>{};

  static String _key(int userId, String learning) => 'words_opened_${userId}_${learning.trim().toLowerCase()}';

  /// Whether [userId] opens [learning]'s Words cards for the first time, and notes that they
  /// did. True for no user or language, and without a store (a test).
  Future<bool> isFirstOpen(int? userId, String? learning) async {
    if (userId == null || learning == null || learning.trim().isEmpty) return true;
    final key = _key(userId, learning);
    if (_firstThisRun.contains(key)) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(key) ?? false) return false;
      _firstThisRun.add(key);
      await prefs.setBool(key, true);
      return true;
    } catch (_) {
      return true;
    }
  }

  /// As if the app had been started again (tests).
  @visibleForTesting
  static void debugNewRun() => _firstThisRun.clear();
}
