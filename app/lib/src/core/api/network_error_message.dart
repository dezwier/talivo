/// Friendly network error helpers.
///
/// Two flavors are provided:
/// - [toFriendlyNetworkMessage] for short, user-facing copy in lists/banners
///   ("You are offline. Reconnect to continue.").
/// - [formatNetworkConnectivityMessage] for the verbose "Cannot connect to
///   server at <url>" copy used by authentication and create flows.
///
/// Both helpers preserve historical detection semantics and exact strings so
/// they can replace inline copies without changing observable behavior.
library;

String toFriendlyNetworkMessage(
  Object error, {
  String fallback = 'Something went wrong. Please try again.',
  String offlineMessage = 'You are offline. Reconnect to continue.',
}) {
  final text = error.toString().toLowerCase();
  if (text.contains('failed host lookup') ||
      text.contains('socketexception') ||
      text.contains('connection refused') ||
      text.contains('network is unreachable') ||
      text.contains('connection closed before full header was received')) {
    return offlineMessage;
  }
  return fallback;
}

/// True when [error]'s string looks like an offline/socket failure, using the
/// same case-sensitive substring checks historically used by auth/create flows.
bool _looksLikeOfflineErrorVerbose(Object error) {
  final s = error.toString();
  return s.contains('Connection refused') ||
      s.contains('Failed host lookup') ||
      s.contains('SocketException');
}

/// When [error] indicates the device cannot reach the API, returns the verbose
/// "Cannot connect to server at <baseUrl>" multi-line message; otherwise
/// returns [fallback].
///
/// Set [includePhysicalDeviceHint] to add the extra bullet about `hostIp` used
/// by the authentication flows.
String formatNetworkConnectivityMessage(
  Object error, {
  required String baseUrl,
  required String fallback,
  bool includePhysicalDeviceHint = false,
}) {
  if (!_looksLikeOfflineErrorVerbose(error)) return fallback;
  final bullets = <String>[
    '• The API server is running',
    '• You are using the correct API URL for your platform',
    if (includePhysicalDeviceHint)
      '• For physical devices, set hostIp in api_config.dart',
  ].join('\n');
  return 'Cannot connect to server at $baseUrl.\n\nPlease ensure:\n$bullets';
}
