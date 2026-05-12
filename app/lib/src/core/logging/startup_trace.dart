import 'package:flutter/foundation.dart';

/// Lightweight startup timeline for cold-start diagnostics in debug builds.
class StartupTrace {
  StartupTrace._();

  static final Stopwatch _stopwatch = Stopwatch();
  static final Set<String> _emittedMarks = <String>{};
  static bool _started = false;

  static void start() {
    if (_started) return;
    _started = true;
    _stopwatch.start();
    mark('main_started');
  }

  static void mark(String label) {
    if (!kDebugMode) return;
    final isNew = _emittedMarks.add(label);
    if (!isNew) return;
    debugPrint('[startup +${_stopwatch.elapsedMilliseconds}ms] $label');
  }
}
