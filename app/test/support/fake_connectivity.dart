import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';

/// A [ConnectivityProvider] that says what the test sets; it never asks the device.
class FakeConnectivity extends ConnectivityProvider {
  FakeConnectivity() : super(connectivity: _SilentPlugin());

  bool _online = true;

  @override
  bool get isOnline => _online;

  /// Tells its listeners, also when nothing changed.
  set online(bool value) {
    _online = value;
    notifyListeners();
  }
}

/// The plugin of a device that never answers.
class _SilentPlugin extends Fake implements Connectivity {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() => Future.any(const []);
}
