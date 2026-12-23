import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_client.dart';

/// How far a free learner is in the free vocab pack ([pack], `A1.1`), and the premium one after it
/// ([next], `A1.2`).
class FreePackProgress {
  const FreePackProgress({required this.pack, required this.next, required this.started, required this.total});

  final String pack;
  final String next;
  final int started;
  final int total;

  bool get isFinished => total > 0 && started >= total;
}

/// How far a free learner is in what is free, and whether the message about a finished pack was
/// shown.
class FreePackService {
  FreePackService._();

  /// `GET /lessons/pack-status`; replaced in tests.
  static Future<dynamic> Function(String native, String learning) fetch = _fetch;

  static Future<dynamic> _fetch(String native, String learning) => ApiClient().get(
        '/lessons/pack-status',
        queryParameters: {'native_language': native, 'learning_language': learning},
      );

  /// Null for Premium, without a free pack, and when the API does not answer.
  static Future<FreePackProgress?> load({required String native, required String learning}) async {
    try {
      final data = await fetch(native, learning);
      if (data is! Map) return null;
      final pack = data['pack'];
      final next = data['next_pack'];
      final total = data['card_count'];
      if (pack is! String || next is! String || total is! int || total <= 0) return null;
      return FreePackProgress(pack: pack, next: next, started: data['started_count'] as int? ?? 0, total: total);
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
