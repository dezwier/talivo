import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/core/api/api_client_error_handling.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';

/// Centralized API client for all HTTP requests.
///
/// Provides:
/// - Automatic token management
/// - Consistent error handling
/// - Retry logic for transient failures (idempotent verbs only)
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

  Never _handleError(http.Response response,
      {bool skipSessionExpiredOn401 = false}) {
    return handleApiHttpError(
      response,
      skipSessionExpiredOn401: skipSessionExpiredOn401,
      onSessionExpired: onSessionExpired,
      sessionExpiredSuppressCount: _sessionExpiredSuppressCount,
    );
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

  /// Build a URI for [path], optionally adding query parameters.
  Uri _buildUri(String path, {Map<String, String>? queryParameters}) {
    var uri = Uri.parse('$baseUrl$path');
    if (queryParameters != null && queryParameters.isNotEmpty) {
      uri = uri.replace(queryParameters: queryParameters);
    }
    return uri;
  }

  /// Decode a 2xx JSON response body, returning `null` for empty bodies.
  ///
  /// When [requireJsonContentType] is true (POST), bodies whose Content-Type does
  /// not contain `application/json` are returned as `null` (caller treats as binary).
  dynamic _decodeJsonResponse(
    http.Response response, {
    bool requireJsonContentType = false,
  }) {
    if (response.body.isEmpty) return null;
    if (requireJsonContentType) {
      final contentType = response.headers['content-type']?.toLowerCase() ?? '';
      if (!contentType.contains('application/json')) return null;
    }
    return jsonDecode(response.body);
  }

  /// Issue a single HTTP request with the given [method] and JSON [body].
  Future<http.Response> _dispatch(
    String method,
    Uri uri,
    Map<String, String> headers,
    Object? body,
  ) {
    final encodedBody = body != null ? jsonEncode(body) : null;
    switch (method) {
      case 'GET':
        return http.get(uri, headers: headers);
      case 'POST':
        return http.post(uri, headers: headers, body: encodedBody);
      case 'PUT':
        return http.put(uri, headers: headers, body: encodedBody);
      case 'PATCH':
        return http.patch(uri, headers: headers, body: encodedBody);
      case 'DELETE':
        return http.delete(uri, headers: headers);
      default:
        throw StateError('Unsupported HTTP method: $method');
    }
  }

  /// Shared JSON request pipeline.
  ///
  /// Wraps body encoding, header assembly, dispatch, decoding, and error mapping.
  /// When [retry] is true, the request is wrapped in [_withRetry] (use only for
  /// idempotent verbs).
  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String>? queryParameters,
    Object? body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
    bool retry = false,
    bool requireJsonContentType = false,
  }) {
    Future<dynamic> once() async {
      try {
        final uri = _buildUri(path, queryParameters: queryParameters);
        final headers = await _getHeaders(
          additionalHeaders: additionalHeaders,
          skipAuth: skipAuth,
          authTokenOverride: authTokenOverride,
        );

        final response = await _dispatch(method, uri, headers, body);

        if (response.statusCode >= 200 && response.statusCode < 300) {
          return _decodeJsonResponse(
            response,
            requireJsonContentType: requireJsonContentType,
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

    return retry ? _withRetry(once) : once();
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
  }) {
    return _send(
      'GET',
      path,
      queryParameters: queryParameters,
      additionalHeaders: additionalHeaders,
      skipAuth: skipAuth,
      authTokenOverride: authTokenOverride,
      retry: true,
    );
  }

  /// Perform POST request
  ///
  /// Returns decoded JSON response (or `null` for empty / non-JSON bodies).
  /// Throws [ApiException] on error.
  Future<dynamic> post(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) {
    return _send(
      'POST',
      path,
      body: body,
      additionalHeaders: additionalHeaders,
      skipAuth: skipAuth,
      authTokenOverride: authTokenOverride,
      requireJsonContentType: true,
    );
  }

  /// Perform PUT request
  Future<dynamic> put(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) {
    return _send(
      'PUT',
      path,
      body: body,
      additionalHeaders: additionalHeaders,
      skipAuth: skipAuth,
      authTokenOverride: authTokenOverride,
    );
  }

  /// Perform PATCH request
  Future<dynamic> patch(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) {
    return _send(
      'PATCH',
      path,
      body: body,
      additionalHeaders: additionalHeaders,
      skipAuth: skipAuth,
      authTokenOverride: authTokenOverride,
    );
  }

  /// Perform DELETE request
  Future<dynamic> delete(
    String path, {
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) {
    return _send(
      'DELETE',
      path,
      additionalHeaders: additionalHeaders,
      skipAuth: skipAuth,
      authTokenOverride: authTokenOverride,
    );
  }

  /// Perform multipart POST request (for file uploads)
  ///
  /// [files] entries can be [File], `({List<int> bytes, String filename})`, or a list of those records.
  ///
  /// Returns decoded JSON response, or `{'success': true}` for binary responses.
  /// Throws [ApiException] on error.
  Future<dynamic> postMultipart(
    String path, {
    Map<String, String>? fields,
    Map<String, dynamic>? files,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    try {
      final uri = _buildUri(path);
      final headers = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );
      headers.remove('Content-Type');

      final request = http.MultipartRequest('POST', uri)
        ..headers.addAll(headers);

      if (fields != null) {
        request.fields.addAll(fields);
      }

      if (files != null) {
        for (final entry in files.entries) {
          await _addMultipartFiles(request, entry.key, entry.value);
        }
      }

      final response = await http.Response.fromStream(await request.send());

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) return null;
        final contentType = response.headers['content-type'] ?? '';
        if (contentType.startsWith('image/') ||
            contentType.startsWith('application/octet-stream') ||
            contentType.startsWith('application/pdf') ||
            !contentType.contains('application/json')) {
          final imageUrl = response.headers['x-image-url'];
          return {
            'success': true,
            if (imageUrl != null && imageUrl.trim().isNotEmpty)
              'image_url': imageUrl.trim(),
          };
        }
        try {
          return jsonDecode(response.body);
        } catch (_) {
          return {'success': true};
        }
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

  Future<void> _addMultipartFiles(
    http.MultipartRequest request,
    String field,
    Object? value,
  ) async {
    if (value is File) {
      request.files.add(
        await http.MultipartFile.fromPath(field, value.path),
      );
    } else if (value is ({List<int> bytes, String filename})) {
      request.files.add(
        http.MultipartFile.fromBytes(field, value.bytes,
            filename: value.filename),
      );
    } else if (value is List) {
      for (final item in value) {
        if (item is ({List<int> bytes, String filename})) {
          request.files.add(
            http.MultipartFile.fromBytes(field, item.bytes,
                filename: item.filename),
          );
        }
      }
    }
  }

  /// Perform POST request and return raw bytes (for binary responses like images).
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
  Future<({List<int> bytes, Map<String, String> headers, int statusCode})>
      postBytesWithHeaders(
    String path, {
    dynamic body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    final response = await _sendBytes(
      'POST',
      _buildUri(path),
      body: body,
      additionalHeaders: additionalHeaders,
      skipAuth: skipAuth,
      authTokenOverride: authTokenOverride,
    );
    final headers = <String, String>{};
    response.headers.forEach((k, v) {
      headers[k.toLowerCase()] = v;
    });
    return (
      bytes: response.bodyBytes,
      headers: headers,
      statusCode: response.statusCode,
    );
  }

  /// Perform GET request and return raw bytes (e.g. for images).
  Future<List<int>> getBytes(
    String path, {
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    final response = await _sendBytes(
      'GET',
      _buildUri(path),
      additionalHeaders: additionalHeaders,
      skipAuth: skipAuth,
      authTokenOverride: authTokenOverride,
    );
    return response.bodyBytes;
  }

  /// GET raw bytes from a full URL (e.g. for assets served at app root, not under /api/v1).
  Future<List<int>> getBytesFromUrl(
    String fullUrl, {
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    final response = await _sendBytes(
      'GET',
      Uri.parse(fullUrl),
      additionalHeaders: additionalHeaders,
      skipAuth: skipAuth,
      authTokenOverride: authTokenOverride,
    );
    return response.bodyBytes;
  }

  /// Shared raw-bytes pipeline used by [getBytes], [postBytes], [getBytesFromUrl], etc.
  Future<http.Response> _sendBytes(
    String method,
    Uri uri, {
    Object? body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async {
    try {
      final headers = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );
      final response = await _dispatch(method, uri, headers, body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response;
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

  /// Multipart POST that yields decoded NDJSON objects as they arrive.
  Stream<Map<String, dynamic>> postMultipartNdjson(
    String path, {
    Map<String, String>? fields,
    Map<String, dynamic>? files,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
  }) async* {
    try {
      final uri = _buildUri(path);
      final headers = await _getHeaders(
        additionalHeaders: additionalHeaders,
        skipAuth: skipAuth,
        authTokenOverride: authTokenOverride,
      );
      headers.remove('Content-Type');
      headers['Accept'] = 'application/x-ndjson';

      final request = http.MultipartRequest('POST', uri)..headers.addAll(headers);
      if (fields != null) {
        request.fields.addAll(fields);
      }
      if (files != null) {
        for (final entry in files.entries) {
          await _addMultipartFiles(request, entry.key, entry.value);
        }
      }

      final streamed = await request.send();
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        final response = await http.Response.fromStream(streamed);
        _handleError(response, skipSessionExpiredOn401: skipAuth);
      }

      final buffer = StringBuffer();
      await for (final chunk in streamed.stream.transform(utf8.decoder)) {
        buffer.write(chunk);
        var text = buffer.toString();
        final lines = text.split('\n');
        buffer
          ..clear()
          ..write(lines.last);
        for (final line in lines.take(lines.length - 1)) {
          final trimmed = line.trim();
          if (trimmed.isEmpty) continue;
          final decoded = jsonDecode(trimmed);
          if (decoded is Map<String, dynamic>) {
            yield decoded;
          }
        }
      }
      final tail = buffer.toString().trim();
      if (tail.isNotEmpty) {
        final decoded = jsonDecode(tail);
        if (decoded is Map<String, dynamic>) {
          yield decoded;
        }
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
