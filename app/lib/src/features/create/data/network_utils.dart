import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';

class NetworkUtils {
  /// Formats network error messages with helpful connection troubleshooting.
  static String formatNetworkError(dynamic error) {
    return formatNetworkConnectivityMessage(
      error as Object,
      baseUrl: ApiConfig.baseUrl,
      fallback: 'Network error: ${error.toString()}',
    );
  }

  /// Parses error response from API and returns a formatted error message.
  static String parseErrorResponse(dynamic error) {
    if (error is Map<String, dynamic>) {
      if (error.containsKey('detail')) {
        final detail = error['detail'];
        if (detail is String) {
          return detail;
        } else if (detail is List) {
          // If detail is a list of validation errors, format them
          final errors = detail.map((e) {
            if (e is Map) {
              final loc = e['loc'] as List?;
              final msg = e['msg'] as String?;
              if (loc != null && msg != null) {
                return '${loc.join('.')}: $msg';
              }
            }
            return e.toString();
          }).join(', ');
          return 'Validation error: $errors';
        } else {
          return detail.toString();
        }
      }
    }
    return 'Failed to process request';
  }
}

