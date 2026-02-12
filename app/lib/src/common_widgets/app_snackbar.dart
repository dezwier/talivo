import 'package:flutter/material.dart';

/// Central snackbar styling: floating, consistent colors for success/warning/error.
/// Use [showSuccess], [showWarning], [showError] to display via ScaffoldMessenger.
class AppSnackbar {
  AppSnackbar._();

  /// Pastel dark green (same as profile charts / card creation success).
  static const Color successBackground = Color(0xFF6B8E5A);

  /// Dark pastel orange for warnings.
  static const Color warningBackground = Color(0xFFB87D4A);

  /// Dark pastel red for errors.
  static const Color errorBackground = Color(0xFF8B4A4A);

  static const EdgeInsets _margin = EdgeInsets.only(top: 48, right: 16, left: 16, bottom: 16);
  static const Duration _defaultDuration = Duration(seconds: 3);
  static const Duration _shortDuration = Duration(seconds: 2);

  /// Builds a floating snackbar with the given content and style.
  static SnackBar _build({
    required String message,
    required Color backgroundColor,
    Duration? duration,
  }) {
    return SnackBar(
      content: Text(message),
      backgroundColor: backgroundColor,
      behavior: SnackBarBehavior.floating,
      margin: _margin,
      duration: duration ?? _defaultDuration,
    );
  }

  /// Shows a success snackbar (dark green).
  static void showSuccess(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      _build(
        message: message,
        backgroundColor: successBackground,
        duration: duration ?? _defaultDuration,
      ),
    );
  }

  /// Shows a warning snackbar (dark pastel orange).
  static void showWarning(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      _build(
        message: message,
        backgroundColor: warningBackground,
        duration: duration ?? _defaultDuration,
      ),
    );
  }

  /// Shows an error snackbar (dark pastel red).
  static void showError(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      _build(
        message: message,
        backgroundColor: errorBackground,
        duration: duration ?? _defaultDuration,
      ),
    );
  }

  /// Short success (e.g. "Changes saved") with 2s duration.
  static void showSuccessShort(BuildContext context, String message) {
    showSuccess(context, message, duration: _shortDuration);
  }
}
