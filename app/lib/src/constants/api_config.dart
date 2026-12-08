import 'package:flutter/foundation.dart' show debugPrint;
import 'package:lfd_app_check/lfd_app_check.dart';

import 'package:archipelago/src/features/shared/data/token_storage.dart';

bool _apiKeyConfigLogged = false;

/// From `.dart_defines.json` (learnfromdata shared/release).
const _apiKeyFromDefine = String.fromEnvironment('API_CLIENT_KEY');

class ApiConfig {
  /// The API this build talks to: production unless the build passes another
  /// (`make run-app` passes staging; learnfromdata shared/deploy/README.md, "Backend").
  static const String publicApiUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://archipelago-production.up.railway.app',
  );

  static const String apiPrefix = '/api/v1';

  static String get baseUrl => publicApiUrl;

  static String get apiBaseUrl => '$baseUrl$apiPrefix';

  /// App-level API key for the backend gate, baked in at build time.
  static String get apiClientKey => _apiKeyFromDefine;

  /// Default headers for API requests: Content-Type, X-API-Key when set, and the App Check
  /// token once there is one (learnfromdata shared/app_check/SPEC.md).
  static Map<String, String> getDefaultHeaders() {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      ...appCheckHeaders(),
    };
    final key = apiClientKey;
    if (key.isNotEmpty) {
      headers['X-API-Key'] = key;
    }
    if (!_apiKeyConfigLogged) {
      _apiKeyConfigLogged = true;
      debugPrint('flutter: API key sent with requests: ${key.isNotEmpty}');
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
