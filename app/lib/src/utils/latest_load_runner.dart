/// Runs a load one at a time, where the latest request wins: a request while
/// a load runs (with the inputs of when it started) gets one more run after
/// it, however many requests came in. Every caller's future completes after
/// the run that saw its request.
class LatestLoadRunner {
  LatestLoadRunner(this._load);

  final Future<void> Function() _load;
  Future<void>? _running;
  bool _again = false;

  bool get isRunning => _running != null;

  Future<void> request() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    final task = _loop();
    _running = task;
    return task.whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      await _load();
    } while (_again);
  }
}
