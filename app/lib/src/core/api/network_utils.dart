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

}
