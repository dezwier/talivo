import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';

/// Centralized API client for all HTTP requests.
///
/// Provides:
/// - Automatic token management
/// - Consistent error handling
/// - Request/response logging (in debug mode)
/// - Retry logic for transient failures
/// - Optional global 401 handler: when set, called before throwing [AuthenticationException]
class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;
  ApiClient._internal();

  /// When set, invoked on any 401 response before throwing [AuthenticationException].
  /// Register from app (e.g. in [TalivoApp] state) to clear auth, show "Session expired", and navigate to login.
  static void Function()? onSessionExpired;

  /// When > 0, 401 responses do not invoke [onSessionExpired] (e.g. account deletion: JWT invalid while UI tears down).
  static int _sessionExpiredSuppressCount = 0;

  static void beginSuppressSessionExpired() {
    _sessionExpiredSuppressCount++;
  }

  static void endSuppressSessionExpired() {
    if (_sessionExpiredSuppressCount > 0) {
      _sessionExpiredSuppressCount--;
    }
  }

  /// Base URL for API requests
  String get baseUrl => ApiConfig.apiBaseUrl;

  /// Get default headers (Content-Type and X-API-Key from ApiConfig when set)
  Map<String, String> _getDefaultHeaders() {
    return Map<String, String>.from(ApiConfig.getDefaultHeaders());
  }

  /// Get headers with authentication token.
  /// [authTokenOverride] if set, use this token instead of TokenStorage (e.g. for background tasks after logout).
  Future<Map<String, String>> _getHeaders({
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    final headers = Map<String, String>.from(_getDefaultHeaders());

    if (!skipAuth) {
      final token = authTokenOverride ?? await TokenStorage.getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }

    if (additionalHeaders != null) {
      headers.addAll(additionalHeaders);
    }

    return headers;
  }

  /// Parse error response from API
  String _parseErrorResponse(http.Response response) {
    try {
      final error = jsonDecode(response.body) as Map<String, dynamic>;
      final detail = error['detail'];
      if (detail is Map<String, dynamic>) {
        return detail['message'] as String? ??
            'Request failed with status ${response.statusCode}';
      }
      return detail as String? ??
             error['message'] as String? ??
             'Request failed with status ${response.statusCode}';
    } catch (_) {
      // Response is not JSON
      if (response.body.length > 200) {
        return 'Request failed: ${response.statusCode} - ${response.body.substring(0, 200)}...';
      }
      return 'Request failed: ${response.statusCode} - ${response.body}';
    }
  }

  /// Handle HTTP errors and throw appropriate exceptions.
  /// [skipSessionExpiredOn401] when true (e.g. login request with skipAuth): do not call onSessionExpired, so 401 shows as login failed not "session expired".
  Never _handleError(http.Response response, {bool skipSessionExpiredOn401 = false}) {
    final errorMessage = _parseErrorResponse(response);

    switch (response.statusCode) {
      case 401:
        // #region agent log
        try {
          unawaited(
            http
                .post(
                  Uri.parse(
                      'http://127.0.0.1:7242/ingest/ce538201-1b4e-4653-9c89-8ab4124b3e14'),
                  headers: {
                    'Content-Type': 'application/json',
                    'X-Debug-Session-Id': 'da8bbe',
                  },
                  body: jsonEncode({
                    'sessionId': 'da8bbe',
                    'location': 'api_client.dart:_handleError',
                    'message': '401',
                    'hypothesisId': 'H1',
                    'data': {
                      'suppressCount': _sessionExpiredSuppressCount,
                      'skipSessionExpiredOn401': skipSessionExpiredOn401,
                      'willInvokeCallback': !skipSessionExpiredOn401 &&
                          _sessionExpiredSuppressCount == 0,
                    },
                    'timestamp': DateTime.now().millisecondsSinceEpoch,
                  }),
                )
                .catchError(
                    (Object _) => http.Response('', 500)),
          );
        } catch (_) {}
        // #endregion
        if (!skipSessionExpiredOn401 && _sessionExpiredSuppressCount == 0) {
          onSessionExpired?.call();
        }
        throw AuthenticationException(errorMessage);
      case 403:
        try {
          final error = jsonDecode(response.body) as Map<String, dynamic>;
          final detail = error['detail'];
          if (detail is Map<String, dynamic>) {
            throw AuthorizationException(
              errorMessage,
              originalError: detail,
            );
          }
        } catch (e) {
          if (e is AuthorizationException) rethrow;
        }
        throw AuthorizationException(errorMessage);
      case 404:
        throw NotFoundException(errorMessage);
      case 422:
        // Try to parse validation errors
        try {
          final error = jsonDecode(response.body) as Map<String, dynamic>;
          final errors = error['errors'] as Map<String, dynamic>?;
          throw ValidationException(errorMessage, errors: errors);
        } catch (_) {
          throw ValidationException(errorMessage);
        }
      case 409:
        throw HttpException('Conflict: $errorMessage', response.statusCode);
      case >= 500:
        throw ServerException(errorMessage, response.statusCode);
      default:
        throw HttpException(errorMessage, response.statusCode);
    }
  }

  /// Retry idempotent GET on transient failures (network/socket errors, 5xx). Max [maxAttempts] tries.
  Future<T> _withRetry<T>(
    Future<T> Function() fn, {
    int maxAttempts = 3,
  }) async {
    int attempt = 0;
    while (true) {
      try {
        return await fn();
      } catch (e) {
        final isRetryable = e is ServerException || e is NetworkException;
        attempt++;
        if (!isRetryable || attempt >= maxAttempts) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 300 * attempt));
      }
    }
  }

  /// Perform GET request
  ///
  /// [path] - API endpoint path (e.g., '/topics' or '/concepts/123')
  /// [queryParameters] - Optional query parameters
  /// [additionalHeaders] - Optional additional headers
  /// [skipAuth] - If true, skip adding authentication token
  /// [authTokenOverride] - If set, use this token instead of TokenStorage (e.g. background task after logout)
  ///
  /// Returns decoded JSON response
  /// Throws [ApiException] on error
  /// Retries on transient failures (network errors, 5xx) up to 3 times.
  Future<dynamic> get(
    String path, {
    Map<String, String>? queryParameters,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    if (kDebugMode) {
      debugPrint('API GET $path');
    }
    return _withRetry(() => _getOnce(
          path,
          queryParameters: queryParameters,
          additionalHeaders: additionalHeaders,
          skipAuth: skipAuth,
          authTokenOverride: authTokenOverride,
        ));
  }

  Future<dynamic> _getOnce(
    String path, {
    Map<String, String>? queryParameters,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    try {
      var uri = Uri.parse('$baseUrl$path');
      if (queryParameters != null && queryParameters.isNotEmpty) {
        uri = uri.replace(queryParameters: queryParameters);
      }

      final headers = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );

      final response = await http.get(uri, headers: headers);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) {
          return null;
        }
        return jsonDecode(response.body);
      }
      if (response.statusCode >= 500) {
        throw ServerException(
          _parseErrorResponse(response),
          response.statusCode,
        );
      }
      _handleError(response, skipSessionExpiredOn401: skipAuth);
    } on ApiException {
      rethrow;
    } catch (e) {
      if (e is ApiException) rethrow;
      throw NetworkException(
        'Network error: ${e.toString()}',
        originalError: e,
      );
    }
  }

  /// Perform POST request
  ///
  /// [path] - API endpoint path
  /// [body] - Request body (will be JSON encoded)
  /// [additionalHeaders] - Optional additional headers
  /// [skipAuth] - If true, skip adding authentication token
  /// [authTokenOverride] - If set, use this token instead of TokenStorage
  ///
  /// Returns decoded JSON response
  /// Throws [ApiException] on error
  Future<dynamic> post(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    if (kDebugMode) {
      debugPrint('API POST $path');
    }
    try {
      final uri = Uri.parse('$baseUrl$path');
      final headers = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );

      final response = await http.post(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) {
          return null;
        }
        // Check Content-Type header - only parse as JSON if it's application/json
        final contentType = response.headers['content-type']?.toLowerCase() ?? '';
        if (contentType.contains('application/json')) {
          return jsonDecode(response.body);
        } else {
          // For non-JSON responses (like binary files), return null
          // The caller should handle binary responses differently
          return null;
        }
      } else {
        _handleError(response, skipSessionExpiredOn401: skipAuth);
      }
    } on ApiException {
      rethrow;
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }
      throw NetworkException(
        'Network error: ${e.toString()}',
        originalError: e,
      );
    }
  }

  /// Perform PUT request
  /// 
  /// [path] - API endpoint path
  /// [body] - Request body (will be JSON encoded)
  /// [additionalHeaders] - Optional additional headers
  /// [skipAuth] - If true, skip adding authentication token
  /// 
  /// Returns decoded JSON response
  /// Throws [ApiException] on error
  Future<dynamic> put(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    if (kDebugMode) {
      debugPrint('API PUT $path');
    }
    try {
      final uri = Uri.parse('$baseUrl$path');
      final headers = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );

      final response = await http.put(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) {
          return null;
        }
        return jsonDecode(response.body);
      } else {
        _handleError(response, skipSessionExpiredOn401: skipAuth);
      }
    } on ApiException {
      rethrow;
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }
      throw NetworkException(
        'Network error: ${e.toString()}',
        originalError: e,
      );
    }
  }

  /// Perform PATCH request
  /// 
  /// [path] - API endpoint path
  /// [body] - Request body (will be JSON encoded)
  /// [additionalHeaders] - Optional additional headers
  /// [skipAuth] - If true, skip adding authentication token
  /// 
  /// Returns decoded JSON response
  /// Throws [ApiException] on error
  Future<dynamic> patch(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    if (kDebugMode) {
      debugPrint('API PATCH $path');
    }
    try {
      final uri = Uri.parse('$baseUrl$path');
      final headers = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );

      final response = await http.patch(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) {
          return null;
        }
        return jsonDecode(response.body);
      } else {
        _handleError(response, skipSessionExpiredOn401: skipAuth);
      }
    } on ApiException {
      rethrow;
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }
      throw NetworkException(
        'Network error: ${e.toString()}',
        originalError: e,
      );
    }
  }

  /// Perform DELETE request
  /// 
  /// [path] - API endpoint path
  /// [additionalHeaders] - Optional additional headers
  /// [skipAuth] - If true, skip adding authentication token
  /// 
  /// Returns decoded JSON response (if any)
  /// Throws [ApiException] on error
  Future<dynamic> delete(
    String path, {
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    if (kDebugMode) {
      debugPrint('API DELETE $path');
    }
    try {
      final uri = Uri.parse('$baseUrl$path');
      final headers = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );

      final response = await http.delete(uri, headers: headers);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) {
          return null;
        }
        return jsonDecode(response.body);
      } else {
        _handleError(response, skipSessionExpiredOn401: skipAuth);
      }
    } on ApiException {
      rethrow;
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }
      throw NetworkException(
        'Network error: ${e.toString()}',
        originalError: e,
      );
    }
  }

  /// Perform multipart POST request (for file uploads)
  /// 
  /// [path] - API endpoint path
  /// [fields] - Form fields
  /// [files] - Map of field name to file bytes and filename, or File object
  /// [additionalHeaders] - Optional additional headers
  /// [skipAuth] - If true, skip adding authentication token
  /// 
  /// Returns decoded JSON response
  /// Throws [ApiException] on error
  Future<dynamic> postMultipart(
    String path, {
    Map<String, String>? fields,
    Map<String, dynamic>? files, // Can be ({List<int> bytes, String filename}) or File
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl$path');
      final headers = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );
      
      // Remove Content-Type header for multipart (http package will set it)
      headers.remove('Content-Type');

      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll(headers);

      // Add fields
      if (fields != null) {
        request.fields.addAll(fields);
      }

      // Add files
      if (files != null) {
        for (final entry in files.entries) {
          final value = entry.value;
          if (value is File) {
            request.files.add(
              await http.MultipartFile.fromPath(entry.key, value.path),
            );
          } else if (value is ({List<int> bytes, String filename})) {
            request.files.add(
              http.MultipartFile.fromBytes(
                entry.key,
                value.bytes,
                filename: value.filename,
              ),
            );
          } else if (value is List) {
            // Multiple files under the same field name (e.g. for batch uploads)
            for (final item in value) {
              if (item is ({List<int> bytes, String filename})) {
                request.files.add(
                  http.MultipartFile.fromBytes(
                    entry.key,
                    item.bytes,
                    filename: item.filename,
                  ),
                );
              }
            }
          }
        }
      }

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) {
          return null;
        }
        
        // Check if response is binary (image, file, etc.)
        final contentType = response.headers['content-type'] ?? '';
        if (contentType.startsWith('image/') || 
            contentType.startsWith('application/octet-stream') ||
            contentType.startsWith('application/pdf') ||
            !contentType.contains('application/json')) {
          // For binary responses, return success indicator
          // The actual file data isn't needed for upload endpoints
          return {'success': true};
        }
        
        // Try to parse as JSON
        try {
          return jsonDecode(response.body);
        } catch (e) {
          // If JSON parsing fails but status is success, assume it's binary
          return {'success': true};
        }
      } else {
        _handleError(response, skipSessionExpiredOn401: skipAuth);
      }
    } on ApiException {
      rethrow;
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }
      throw NetworkException(
        'Network error: ${e.toString()}',
        originalError: e,
      );
    }
  }

  /// Perform POST request and return raw bytes (for binary responses like images)
  /// 
  /// [path] - API endpoint path
  /// [body] - Request body (will be JSON encoded)
  /// [additionalHeaders] - Optional additional headers
  /// [skipAuth] - If true, skip adding authentication token
  /// 
  /// Returns raw response bytes
  /// Throws [ApiException] on error
  Future<List<int>> postBytes(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    final result = await postBytesWithHeaders(
      path,
      body: body,
      additionalHeaders: additionalHeaders,
      skipAuth: skipAuth,
      authTokenOverride: authTokenOverride,
    );
    return result.bytes;
  }

  /// POST and return bytes plus response headers (e.g. Content-Disposition for filename).
  Future<({List<int> bytes, Map<String, String> headers})> postBytesWithHeaders(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    if (kDebugMode) {
      debugPrint('API POST $path (bytes)');
    }
    try {
      final uri = Uri.parse('$baseUrl$path');
      final requestHeaders = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );

      final response = await http.post(
        uri,
        headers: requestHeaders,
        body: body != null ? jsonEncode(body) : null,
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final headers = <String, String>{};
        response.headers.forEach((k, v) {
          headers[k.toLowerCase()] = v;
        });
        return (bytes: response.bodyBytes, headers: headers);
      } else {
        _handleError(response, skipSessionExpiredOn401: skipAuth);
      }
    } on ApiException {
      rethrow;
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }
      throw NetworkException(
        'Network error: ${e.toString()}',
        originalError: e,
      );
    }
  }

  /// Perform GET request and return raw bytes (e.g. for images).
  /// [path] - API path (e.g. '/assets/123.jpg')
  /// [additionalHeaders] - e.g. {'Cache-Control': 'no-cache'} to bypass cache
  Future<List<int>> getBytes(
    String path, {
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    if (kDebugMode) {
      debugPrint('API GET $path (bytes)');
    }
    try {
      final uri = Uri.parse('$baseUrl$path');
      final headers = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.bodyBytes;
      } else {
        _handleError(response, skipSessionExpiredOn401: skipAuth);
      }
    } on ApiException {
      rethrow;
    } catch (e) {
      if (e is ApiException) rethrow;
      throw NetworkException(
        'Network error: ${e.toString()}',
        originalError: e,
      );
    }
  }

  /// GET raw bytes from a full URL (e.g. for assets served at app root, not under /api/v1).
  Future<List<int>> getBytesFromUrl(
    String fullUrl, {
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    if (kDebugMode) {
      debugPrint('API GET $fullUrl (bytes)');
    }
    try {
      final uri = Uri.parse(fullUrl);
      final headers = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.bodyBytes;
      } else {
        _handleError(response, skipSessionExpiredOn401: skipAuth);
      }
    } on ApiException {
      rethrow;
    } catch (e) {
      if (e is ApiException) rethrow;
      throw NetworkException(
        'Network error: ${e.toString()}',
        originalError: e,
      );
    }
  }
}
