import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/shared/domain/streaks.dart';

/// The run of right answers the user is on, across lessons and across symbols, words and rules.
///
/// The API keeps it as lessons are recorded; the app carries it between lessons itself, so the
/// next lesson goes on at once, also while the last one still waits to be sent. [base] is the
/// run as of the last finished lesson: read from the API once per sign-in, then kept here.
class AnswerStreak {
  /// Reads the user's streaks from the API. Replaced in tests.
  static Future<Streaks> Function() fetch = _fetch;

  static int _base = 0;
  static int _live = 0;
  static bool _asked = false;
  static int _commits = 0;

  /// The run as of the last finished lesson.
  static int get base => _base;

  /// Asks the API for the run, once per sign-in; true when [base] changed. A lesson finished
  /// while the answer was under way wins: the answer would be from before it.
  static Future<bool> load() async {
    if (_asked) return false;
    _asked = true;
    final commits = _commits;
    try {
      final streaks = await fetch();
      if (commits != _commits || streaks.answerStreak == _base) return false;
      _base = _live = streaks.answerStreak;
      return true;
    } catch (_) {
      _asked = false; // no connection: asked again at the next lesson
      return false;
    }
  }

  /// [base] carried through a lesson's [results] so far, in the order asked: one more for each
  /// answer that was right at once, back to nothing on any other. Remembered for [commit].
  static int through(Iterable<bool> results) {
    var run = _base;
    for (final right in results) {
      run = right ? run + 1 : 0;
    }
    return _live = run;
  }

  /// A lesson has started: what an abandoned one counted is forgotten.
  static void start() => _live = _base;

  /// The lesson is finished and kept: the next one goes on from where it ended.
  static void commit() {
    _base = _live;
    _commits++;
  }

  /// Another user (or the same one without their data): nothing is known.
  static void reset() {
    _base = _live = 0;
    _asked = false;
    _commits++;
  }

  static Future<Streaks> _fetch() async =>
      Streaks.fromJson(await ApiClient().get('/users/me/streaks') as Map<String, dynamic>);
}
