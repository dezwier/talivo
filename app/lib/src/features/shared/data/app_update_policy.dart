import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:archipelago/src/constants/app_version.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';

const String kIosAppStoreUrl = 'https://apps.apple.com/app/id6760356077';
const String kAndroidPlayStoreUrl =
    'https://play.google.com/store/apps/details?id=ai.learnfromdata.talivo';
const MethodChannel kInstallSourceChannel =
    MethodChannel('ai.learnfromdata.talivo/install');

/// Parse `1.3.0+37` / `1.3` into comparable numeric parts.
List<int> parseAppVersion(String raw) {
  final core = raw.trim().split('+').first.split('-').first;
  if (core.isEmpty) return const [0];
  return core.split('.').map((part) => int.tryParse(part) ?? 0).toList();
}

int compareMinorLine(String left, String right) {
  final a = parseAppVersion(left);
  final b = parseAppVersion(right);
  final leftMajor = a.isNotEmpty ? a[0] : 0;
  final leftMinor = a.length > 1 ? a[1] : 0;
  final rightMajor = b.isNotEmpty ? b[0] : 0;
  final rightMinor = b.length > 1 ? b[1] : 0;
  if (leftMajor != rightMajor) return leftMajor.compareTo(rightMajor);
  return leftMinor.compareTo(rightMinor);
}

int compareAppVersions(String left, String right) {
  final a = parseAppVersion(left);
  final b = parseAppVersion(right);
  final length = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < length; i++) {
    final av = i < a.length ? a[i] : 0;
    final bv = i < b.length ? b[i] : 0;
    if (av != bv) return av.compareTo(bv);
  }
  return 0;
}

String? maxAppVersion(Iterable<String> versions) {
  String? best;
  for (final version in versions) {
    final trimmed = version.trim();
    if (trimmed.isEmpty) continue;
    if (best == null || compareAppVersions(trimmed, best) > 0) {
      best = trimmed;
    }
  }
  return best;
}

bool isAppUpdateRequired({
  required String currentVersion,
  String minVersion = '',
  String latestVersion = '',
}) {
  final requiredVersion = maxAppVersion([minVersion, latestVersion]);
  if (requiredVersion == null) return false;
  // Patch releases (1.3.0 vs 1.3.1) stay compatible. Block only when the
  // major or minor line moves (1.3 → 1.4).
  return compareMinorLine(currentVersion, requiredVersion) < 0;
}

class AppVersionPolicy {
  const AppVersionPolicy({
    required this.minAppVersion,
    required this.latestAppVersion,
    required this.iosStoreUrl,
    required this.androidStoreUrl,
  });

  final String minAppVersion;
  final String latestAppVersion;
  final String iosStoreUrl;
  final String androidStoreUrl;

  factory AppVersionPolicy.fromJson(Map<String, dynamic> json) {
    return AppVersionPolicy(
      minAppVersion: (json['min_app_version'] as String? ?? '').trim(),
      latestAppVersion: (json['latest_app_version'] as String? ?? '').trim(),
      iosStoreUrl: (json['ios_store_url'] as String? ?? kIosAppStoreUrl).trim(),
      androidStoreUrl:
          (json['android_store_url'] as String? ?? kAndroidPlayStoreUrl).trim(),
    );
  }

  String get storeUrl {
    if (kIsWeb) return kIosAppStoreUrl;
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return iosStoreUrl.isEmpty ? kIosAppStoreUrl : iosStoreUrl;
      default:
        return androidStoreUrl.isEmpty ? kAndroidPlayStoreUrl : androidStoreUrl;
    }
  }
}

class AppUpdateChecker {
  AppUpdateChecker({
    ApiClient? apiClient,
    Future<String> Function()? currentVersion,
    Future<bool> Function()? isTestFlight,
  })  : _apiClient = apiClient ?? ApiClient(),
        _currentVersion = currentVersion,
        _isTestFlight = isTestFlight;

  final ApiClient _apiClient;
  final Future<String> Function()? _currentVersion;
  final Future<bool> Function()? _isTestFlight;

  Future<({bool updateRequired, String storeUrl})> check() async {
    if (kIsWeb) {
      return (updateRequired: false, storeUrl: kIosAppStoreUrl);
    }
    if (await resolveIsTestFlight()) {
      return (updateRequired: false, storeUrl: kIosAppStoreUrl);
    }

    AppVersionPolicy? policy;
    try {
      final data =
          await _apiClient.get('/config/app-version') as Map<String, dynamic>;
      policy = AppVersionPolicy.fromJson(data);
    } on ApiException {
      policy = null;
    } catch (_) {
      policy = null;
    }

    return (
      updateRequired: isAppUpdateRequired(
        currentVersion: await resolveCurrentVersion(),
        minVersion: policy?.minAppVersion ?? '',
        latestVersion: policy?.latestAppVersion ?? '',
      ),
      storeUrl: storeUrlFor(policy),
    );
  }

  Future<String> resolveCurrentVersion() async {
    final currentVersion = _currentVersion;
    if (currentVersion != null) return currentVersion();
    try {
      final info = await PackageInfo.fromPlatform();
      final version = info.version.trim();
      if (version.isNotEmpty) return version;
    } catch (_) {}
    return appVersion;
  }

  Future<bool> resolveIsTestFlight() async {
    final isTestFlight = _isTestFlight;
    if (isTestFlight != null) return isTestFlight();
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return false;
    try {
      final value =
          await kInstallSourceChannel.invokeMethod<bool>('isTestFlight');
      return value ?? false;
    } catch (_) {
      return false;
    }
  }

  String storeUrlFor(AppVersionPolicy? policy) {
    return policy?.storeUrl ??
        (defaultTargetPlatform == TargetPlatform.iOS
            ? kIosAppStoreUrl
            : kAndroidPlayStoreUrl);
  }
}
