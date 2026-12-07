/// Custom exceptions for API errors
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final dynamic originalError;

  ApiException(this.message, {this.statusCode, this.originalError});

  @override
  String toString() => message;
}

/// Exception for network/connection errors
class NetworkException extends ApiException {
  NetworkException(super.message, {super.originalError});
}

/// Exception for HTTP errors (4xx, 5xx)
class HttpException extends ApiException {
  HttpException(super.message, int statusCode, {super.originalError})
      : super(statusCode: statusCode);
}

/// Exception for authentication errors (401)
class AuthenticationException extends HttpException {
  AuthenticationException(String message, {dynamic originalError})
      : super(message, 401, originalError: originalError);
}

/// Exception for authorization errors (403)
class AuthorizationException extends HttpException {
  AuthorizationException(String message, {dynamic originalError})
      : super(message, 403, originalError: originalError);
}

/// Exception for not found errors (404)
class NotFoundException extends HttpException {
  NotFoundException(String message, {dynamic originalError})
      : super(message, 404, originalError: originalError);
}

/// Exception for validation errors (422)
class ValidationException extends HttpException {
  final Map<String, dynamic>? errors;

  ValidationException(String message, {this.errors, dynamic originalError})
      : super(message, 422, originalError: originalError);
}

/// Too many requests (429): the API's request limit (`rate_limited`), or a daily allowance.
/// [retryAfter]: when to try again, if the API said.
class RateLimitException extends HttpException {
  final String? code;
  final Duration? retryAfter;

  RateLimitException(String message, {this.code, this.retryAfter, dynamic originalError})
      : super(message, 429, originalError: originalError);
}

/// Exception for server errors (500+)
class ServerException extends HttpException {
  ServerException(super.message, super.statusCode, {super.originalError});
}
