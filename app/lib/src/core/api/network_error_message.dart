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
