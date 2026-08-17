import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:archipelago/src/constants/app_version.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';

const String kIosAppStoreUrl = 'https://apps.apple.com/app/id6760356077';
const String kAndroidPlayStoreUrl =
    'https://play.google.com/store/apps/details?id=ai.learnfromdata.talivo';
const String kIosAppStoreLookupUrl =
    'https://itunes.apple.com/lookup?bundleId=ai.learnfromdata.talivo';

/// Parse `1.3.0+37` / `1.3` into comparable numeric parts.
List<int> parseAppVersion(String raw) {
  final core = raw.trim().split('+').first.split('-').first;
  if (core.isEmpty) return const [0];
  return core.split('.').map((part) => int.tryParse(part) ?? 0).toList();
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
  String? storeVersion,
}) {
  final requiredVersion = maxAppVersion([
    minVersion,
    latestVersion,
    if (storeVersion != null) storeVersion,
  ]);
  if (requiredVersion == null) return false;
  return compareAppVersions(currentVersion, requiredVersion) < 0;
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
    http.Client? httpClient,
    String Function()? currentVersion,
    Future<String?> Function()? storeVersionFetcher,
    bool? checkStoreVersion,
  })  : _apiClient = apiClient ?? ApiClient(),
        _httpClient = httpClient,
        _currentVersion = currentVersion ?? (() => appVersion),
        _storeVersionFetcher = storeVersionFetcher,
        _checkStoreVersion = checkStoreVersion ?? _defaultChecksStoreVersion;

  final ApiClient _apiClient;
  final http.Client? _httpClient;
  final String Function() _currentVersion;
  final Future<String?> Function()? _storeVersionFetcher;
  final bool _checkStoreVersion;

  static bool get _defaultChecksStoreVersion =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<({bool updateRequired, String storeUrl})> check() async {
    if (kIsWeb) {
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

    String? storeVersion;
    if (_checkStoreVersion) {
      final fetchStoreVersion = _storeVersionFetcher;
      storeVersion = fetchStoreVersion != null
          ? await fetchStoreVersion()
          : await fetchIosStoreVersion();
    }

    return (
      updateRequired: isAppUpdateRequired(
        currentVersion: _currentVersion(),
        minVersion: policy?.minAppVersion ?? '',
        latestVersion: policy?.latestAppVersion ?? '',
        storeVersion: storeVersion,
      ),
      storeUrl: storeUrlFor(policy),
    );
  }

  Future<String?> fetchIosStoreVersion() async {
    final client = _httpClient ?? http.Client();
    final ownsClient = _httpClient == null;
    try {
      final response = await client
          .get(Uri.parse(kIosAppStoreLookupUrl))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) return null;
      final results = body['results'];
      if (results is! List || results.isEmpty) return null;
      final first = results.first;
      if (first is! Map) return null;
      final version = first['version'];
      return version is String ? version.trim() : null;
    } catch (_) {
      return null;
    } finally {
      if (ownsClient) client.close();
    }
  }

  String storeUrlFor(AppVersionPolicy? policy) {
    return policy?.storeUrl ??
        (defaultTargetPlatform == TargetPlatform.iOS
            ? kIosAppStoreUrl
            : kAndroidPlayStoreUrl);
  }
}
