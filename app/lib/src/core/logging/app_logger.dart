/// Tiny single-call-site logger so future code does not have to choose between
/// `debugPrint`, `print`, or `Sentry.addBreadcrumb` ad-hoc.
///
/// - In debug builds, messages go to `debugPrint` (which respects Flutter's
///   debug log throttling and shows up in DevTools).
/// - In all builds, messages are added to the Sentry breadcrumb trail so any
///   captured exception ships with recent context.
///
/// Designed to be drop-in: callers do not need to wire Sentry themselves and
/// it is safe to call before Sentry is initialized (the call simply no-ops).
library;

import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Severity used by [AppLogger]. Maps to Sentry's [SentryLevel].
enum AppLogLevel { debug, info, warning, error }

class AppLogger {
  const AppLogger._();

  static void debug(String message, {String? category, Map<String, dynamic>? data}) =>
      _log(AppLogLevel.debug, message, category: category, data: data);

  static void info(String message, {String? category, Map<String, dynamic>? data}) =>
      _log(AppLogLevel.info, message, category: category, data: data);

  static void warning(String message, {String? category, Map<String, dynamic>? data}) =>
      _log(AppLogLevel.warning, message, category: category, data: data);

  static void error(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    String? category,
    Map<String, dynamic>? data,
  }) {
    _log(AppLogLevel.error, message, category: category, data: data);
    if (error != null) {
      try {
        Sentry.captureException(error, stackTrace: stackTrace);
      } catch (_) {
        // Sentry not initialized yet — keep going.
      }
    }
  }

  static void _log(
    AppLogLevel level,
    String message, {
    String? category,
    Map<String, dynamic>? data,
  }) {
    if (kDebugMode) {
      final tag = category != null ? '[$category] ' : '';
      debugPrint('${level.name.toUpperCase()} $tag$message');
    }
    try {
      Sentry.addBreadcrumb(
        Breadcrumb(
          message: message,
          level: _toSentryLevel(level),
          category: category,
          data: data,
        ),
      );
    } catch (_) {
      // Sentry not initialized — breadcrumb dropped.
    }
  }

  static SentryLevel _toSentryLevel(AppLogLevel l) {
    switch (l) {
      case AppLogLevel.debug:
        return SentryLevel.debug;
      case AppLogLevel.info:
        return SentryLevel.info;
      case AppLogLevel.warning:
        return SentryLevel.warning;
      case AppLogLevel.error:
        return SentryLevel.error;
    }
  }
}
