import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

class ConnectivityProvider extends ChangeNotifier {
  ConnectivityProvider({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity() {
    _initialize();
  }

  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _subscription;

  bool _isOnline = true;
  bool _isInitialized = false;

  bool get isOnline => _isOnline;
  bool get isInitialized => _isInitialized;

  Future<void> _initialize() async {
    try {
      final results = await _connectivity.checkConnectivity();
      _setOnlineFromResults(results);
    } catch (_) {
      _isOnline = true;
    }
    _isInitialized = true;
    notifyListeners();
    _subscription = _connectivity.onConnectivityChanged.listen(
      _setOnlineFromResults,
      onError: (_) {
        _isOnline = true;
        notifyListeners();
      },
    );
  }

  void _setOnlineFromResults(List<ConnectivityResult> results) {
    final nextOnline = !results.contains(ConnectivityResult.none);
    if (_isOnline == nextOnline && _isInitialized) return;
    _isOnline = nextOnline;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
