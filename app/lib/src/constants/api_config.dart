import 'package:archipelago/src/features/shared/data/token_storage.dart';

class ApiConfig {
  // Public Railway API URL - Update this with your actual Railway deployment URL
  // Example: 'https://your-api.railway.app' or 'https://archipelago-production.up.railway.app'
  static const String publicApiUrl = 'https://archipelago-production.up.railway.app'; // TODO: Replace with your Railway API URL
  
  static const String apiPrefix = '/api/v1';
  
  static String get baseUrl => publicApiUrl;
  
  static String get apiBaseUrl => '$baseUrl$apiPrefix';

  /// Get default headers for API requests (includes Content-Type)
  static Map<String, String> getDefaultHeaders() {
    return {
      'Content-Type': 'application/json',
    };
  }

  /// Get headers with authentication token
  /// Returns headers with Authorization Bearer token if available
  static Future<Map<String, String>> getAuthHeaders() async {
    final headers = getDefaultHeaders();
    final token = await TokenStorage.getToken();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
      // Debug: verify token is being added
      print('DEBUG: Adding Authorization header with token (length: ${token.length})');
    } else {
      print('DEBUG: No token found in TokenStorage');
    }
    return headers;
  }
}

