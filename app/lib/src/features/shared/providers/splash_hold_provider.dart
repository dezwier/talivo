import 'package:flutter/foundation.dart';

/// Tracks whether the initial page (Leitner bins + counters when logged in) has finished loading.
/// Splash stays visible until this is true for logged-in users.
class SplashHoldProvider extends ChangeNotifier {
  bool _isInitialPageReady = false;

  bool get isInitialPageReady => _isInitialPageReady;

  void setInitialPageReady(bool value) {
    if (_isInitialPageReady == value) return;
    _isInitialPageReady = value;
    notifyListeners();
  }

  /// Call when user logs out so the next cold start (or login) shows splash again until Leitner loads.
  void reset() {
    if (!_isInitialPageReady) return;
    _isInitialPageReady = false;
    notifyListeners();
  }
}
