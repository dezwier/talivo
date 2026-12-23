import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_client.dart';

/// A free pack the learner finished, and the premium one after it (`A1.1`, `A1.2`).
class FinishedPack {
  const FinishedPack({required this.finished, required this.next});

  final String finished;
  final String next;
}

/// When a free learner is through what is free: which vocab pack they finished, and whether the
/// message about it was shown.
class FinishedPackService {
  FinishedPackService._();

  /// `GET /lessons/pack-status`; replaced in tests.
  static Future<dynamic> Function(String native, String learning) fetch = _fetch;

  static Future<dynamic> _fetch(String native, String learning) => ApiClient().get(
        '/lessons/pack-status',
        queryParameters: {'native_language': native, 'learning_language': learning},
      );

  /// Null while cards of the free packs are left, for Premium, and when the API does not answer.
  static Future<FinishedPack?> load({required String native, required String learning}) async {
    try {
      final data = await fetch(native, learning);
      if (data is! Map) return null;
      final finished = data['finished_pack'];
      final next = data['next_pack'];
      return finished is String && next is String ? FinishedPack(finished: finished, next: next) : null;
    } catch (_) {
      return null;
    }
  }

  /// True the first time for [what] (`vocab-A1.1`, `theory-A1`) on this device: the message about
  /// a finished pack shows once per learner and language.
  static Future<bool> firstTime({required int userId, required String learning, required String what}) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'pack_finished_shown_${userId}_${learning}_$what';
    if (prefs.getBool(key) == true) return false;
    await prefs.setBool(key, true);
    return true;
  }
}
