import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:lfd_api/lfd_api.dart' as lfd;
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/core/api/api_client_error_handling.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';

/// Centralized API client for all HTTP requests, on the shared lfd_api client
/// (learnfromdata shared/api/SPEC.md), which sends the token and the client key and retries
/// reads after a network error or a 502/503/504. Talivo keeps its own errors:
/// - Typed [ApiException]s by status ([RateLimitException] for a 429)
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

  /// Requests go out with full URLs ([_buildUri]), so the base URL can follow [ApiConfig].
  final lfd.ApiClient _api = lfd.ApiClient(
    baseUrl: '',
    token: TokenStorage.getToken,
    headers: ApiConfig.getDefaultHeaders,
    timeout: null, // none, as before: generation and uploads can take long
    uploadTimeout: null,
  );

  /// The token goes in unless [skipAuth]; [authTokenOverride] replaces the stored one.
  ({bool skipAuth, Map<String, String>? headers}) _auth(
    Map<String, String>? additionalHeaders,
    bool skipAuth,
    String? authTokenOverride,
  ) {
    if (skipAuth || authTokenOverride == null) {
      return (skipAuth: skipAuth, headers: additionalHeaders);
    }
    return (
      skipAuth: true,
      headers: {
        ...?additionalHeaders,
        if (authTokenOverride.isNotEmpty) 'Authorization': 'Bearer $authTokenOverride',
      },
    );
  }

  /// One request through lfd_api; no answer is a [NetworkException].
  Future<http.Response> _request(
    String method,
    Uri uri, {
    Object? body,
    Map<String, String>? additionalHeaders,
    bool skipAuth = false,
    String? authTokenOverride,
    bool retry = false,
  }) async {
    final auth = _auth(additionalHeaders, skipAuth, authTokenOverride);
    try {
      return await _api.send(method, '$uri',
          body: body, headers: auth.headers, skipAuth: auth.skipAuth, retry: retry);
    } on lfd.ApiException catch (e) {
      throw NetworkException('Network error: ${e.cause ?? e.message}', originalError: e.cause ?? e);
    }
  }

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

  /// Shared JSON request pipeline: send (lfd_api), decode, map errors.
  /// [retry]: a GET is tried again after a network error or a 502/503/504.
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
  }) async {
    final response = await _request(
      method,
      _buildUri(path, queryParameters: queryParameters),
      body: body,
      additionalHeaders: additionalHeaders,
      skipAuth: skipAuth,
      authTokenOverride: authTokenOverride,
      retry: retry,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      try {
        return _decodeJsonResponse(response, requireJsonContentType: requireJsonContentType);
      } on FormatException catch (e) {
        throw NetworkException('Network error: $e', originalError: e);
      }
    }
    _handleError(response, skipSessionExpiredOn401: skipAuth);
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
      final auth = _auth(additionalHeaders, skipAuth, authTokenOverride);
      final http.Response response;
      try {
        response = await _api.sendMultipart(
          '${_buildUri(path)}',
          fields: fields,
          files: await _apiFiles(files),
          headers: auth.headers,
          skipAuth: auth.skipAuth,
        );
      } on lfd.ApiException catch (e) {
        throw NetworkException('Network error: ${e.cause ?? e.message}', originalError: e.cause ?? e);
      }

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

  /// [files] as lfd_api files: a [File], `({List<int> bytes, String filename})`, or a list of those.
  Future<List<lfd.ApiFile>> _apiFiles(Map<String, dynamic>? files) async {
    final out = <lfd.ApiFile>[];
    for (final entry in (files ?? const <String, dynamic>{}).entries) {
      final items = entry.value is List ? entry.value as List : [entry.value];
      for (final item in items) {
        if (item is File) {
          out.add(lfd.ApiFile(entry.key, await item.readAsBytes(),
              filename: item.path.split(Platform.pathSeparator).last));
        } else if (item is ({List<int> bytes, String filename})) {
          out.add(lfd.ApiFile(entry.key, item.bytes, filename: item.filename));
        }
      }
    }
    return out;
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
    final response = await _request(
      method,
      uri,
      body: body,
      additionalHeaders: additionalHeaders,
      skipAuth: skipAuth,
      authTokenOverride: authTokenOverride,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    _handleError(response, skipSessionExpiredOn401: skipAuth);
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
