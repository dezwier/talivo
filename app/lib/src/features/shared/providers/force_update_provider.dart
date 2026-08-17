import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:archipelago/src/features/shared/data/app_update_policy.dart';

/// Blocks the app when the installed build is below the required store version.
class ForceUpdateProvider extends ChangeNotifier {
  ForceUpdateProvider({
    AppUpdateChecker? checker,
    bool updateRequired = false,
    String storeUrl = kIosAppStoreUrl,
  })  : _checker = checker ?? AppUpdateChecker(),
        _updateRequired = updateRequired,
        _storeUrl = storeUrl;

  final AppUpdateChecker _checker;

  bool _updateRequired;
  String _storeUrl;

  bool get updateRequired => _updateRequired;
  String get storeUrl => _storeUrl;

  Future<void> refresh() async {
    final result = await _checker.check();
    if (_updateRequired == result.updateRequired &&
        _storeUrl == result.storeUrl) {
      return;
    }
    _updateRequired = result.updateRequired;
    _storeUrl = result.storeUrl;
    notifyListeners();
  }

  Future<void> openStore() async {
    final uri = Uri.parse(_storeUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
