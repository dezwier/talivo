import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// Remembers, on the device, which learning languages a user has opened the cards of, for Words
/// and for Phrases apart.
/// The first time (onboarding, or a language new to them) the cards stand in course order, and
/// stay so until the app is started again; any time after they start in a random order.
class WordsFirstOpenStore {
  const WordsFirstOpenStore();

  /// The keys first opened since the app started: still "the first time".
  static final Set<String> _firstThisRun = <String>{};

  static String _key(int userId, String learning, CardKind kind) =>
      'words_opened_${userId}_${learning.trim().toLowerCase()}${kind.storageSuffix}';

  /// Whether [userId] opens [learning]'s cards of [kind] for the first time, and notes that they
  /// did. True for no user or language, and without a store (a test).
  Future<bool> isFirstOpen(int? userId, String? learning, {required CardKind kind}) async {
    if (userId == null || learning == null || learning.trim().isEmpty) return true;
    final key = _key(userId, learning, kind);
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
