// Implementation for platforms with dart:io (mobile, desktop).
import 'dart:io' show Platform;

String apiClientKeyFromEnvironment() =>
    Platform.environment['API_CLIENT_KEY'] ?? '';
