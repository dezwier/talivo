import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:lfd_api/lfd_api.dart' as lfd;

import 'package:archipelago/src/core/api/api_exceptions.dart';

/// Parses error message from JSON (or plain) API error bodies.
String parseApiErrorResponse(http.Response response) {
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
    if (response.body.length > 200) {
      return 'Request failed: ${response.statusCode} - ${response.body.substring(0, 200)}...';
    }
    return 'Request failed: ${response.statusCode} - ${response.body}';
  }
}

/// Maps HTTP status to typed [ApiException]s and optional session-expired callback.
///
/// [skipSessionExpiredOn401] when true (e.g. login with skipAuth): do not call [onSessionExpired].
Never handleApiHttpError(
  http.Response response, {
  required bool skipSessionExpiredOn401,
  required void Function()? onSessionExpired,
  required int sessionExpiredSuppressCount,
}) {
  final errorMessage = parseApiErrorResponse(response);

  switch (response.statusCode) {
    case 401:
      if (!skipSessionExpiredOn401 && sessionExpiredSuppressCount == 0) {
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
      try {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        final errors = error['errors'] as Map<String, dynamic>?;
        throw ValidationException(errorMessage, errors: errors);
      } catch (_) {
        throw ValidationException(errorMessage);
      }
    case 409:
      throw HttpException('Conflict: $errorMessage', response.statusCode);
    case 429:
      final limit = lfd.ApiException.fromResponse(response);
      throw RateLimitException(errorMessage, code: limit.code, retryAfter: limit.retryAfter);
    case >= 500:
      throw ServerException(errorMessage, response.statusCode);
    default:
      throw HttpException(errorMessage, response.statusCode);
  }
}
