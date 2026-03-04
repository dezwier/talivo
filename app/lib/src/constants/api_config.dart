import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show rootBundle;

import 'package:archipelago/src/constants/api_key_env_stub.dart'
    if (dart.library.io) 'package:archipelago/src/constants/api_key_env_io.dart'
    as api_key_env;
import 'package:archipelago/src/features/shared/data/token_storage.dart';

bool _apiKeyConfigLogged = false;

// Must be const: String.fromEnvironment can only be used in const context
const _apiKeyFromDefine = String.fromEnvironment('API_CLIENT_KEY', defaultValue: '');

/// Asset path for API key (must match pubspec.yaml). Used on iOS when dart-define is not passed at build.
const String _apiKeyAssetPath = 'assets/config/api_key.txt';

class ApiConfig {
  // Public Railway API URL - Update this with your actual Railway deployment URL
  // Example: 'https://your-api.railway.app' or 'https://archipelago-production.up.railway.app'
  static const String publicApiUrl = 'https://archipelago-production.up.railway.app'; // TODO: Replace with your Railway API URL
  
  static const String apiPrefix = '/api/v1';
  
  static String get baseUrl => publicApiUrl;
  
  static String get apiBaseUrl => '$baseUrl$apiPrefix';

  static String? _apiKeyFromAsset;

  /// Call before runApp to load API key from assets/config/api_key.txt (required for iOS release when not using --dart-define).
  /// On iOS the bundle can be ready slightly later; we retry once after a short delay if the first load fails.
  static Future<void> loadApiKeyFromAsset() async {
    String? loaded;
    try {
      loaded = (await rootBundle.loadString(_apiKeyAssetPath)).trim();
    } catch (_) {
      // On iOS release, asset bundle timing can cause first load to fail; retry once.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      try {
        loaded = (await rootBundle.loadString(_apiKeyAssetPath)).trim();
      } catch (_) {
        loaded = null;
      }
    }
    _apiKeyFromAsset = (loaded != null && loaded.isNotEmpty) ? loaded : null;
  }

  /// App-level API key for backend gate.
  /// 1. --dart-define=API_CLIENT_KEY (production builds)
  /// 2. assets/config/api_key.txt (debug, run tool/prepare_api_key.sh first)
  /// 3. API_CLIENT_KEY env var (desktop/simulator only)
  static String get apiClientKey {
    if (_apiKeyFromDefine.isNotEmpty) return _apiKeyFromDefine;
    final fromAsset = _apiKeyFromAsset;
    if (fromAsset != null && fromAsset.isNotEmpty) return fromAsset;
    if (kDebugMode) {
      final fromEnv = api_key_env.apiClientKeyFromEnvironment();
      if (fromEnv.isNotEmpty) return fromEnv;
    }
    return '';
  }

  /// Get default headers for API requests (Content-Type and X-API-Key when set)
  static Map<String, String> getDefaultHeaders() {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    final key = apiClientKey;
    if (key.isNotEmpty) {
      headers['X-API-Key'] = key;
    }
    if (!_apiKeyConfigLogged) {
      _apiKeyConfigLogged = true;
      print('flutter: API key sent with requests: ${key.isNotEmpty}');
    }
    return headers;
  }

  /// Get headers with authentication token
  /// Returns headers with Authorization Bearer token if available
  static Future<Map<String, String>> getAuthHeaders() async {
    final headers = getDefaultHeaders();
    final token = await TokenStorage.getToken();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }
}

