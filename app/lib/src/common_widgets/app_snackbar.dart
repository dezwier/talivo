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

  /// Finds a ScaffoldMessenger (from context or root overlay). Avoids "no ScaffoldMessenger found".
  static ScaffoldMessengerState? _messengerOf(BuildContext context) {
    if (!context.mounted) return null;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) return messenger;
    // Fallback: try root navigator's overlay context (e.g. when auth view is not under same scaffold).
    final nav = Navigator.maybeOf(context, rootNavigator: true);
    if (nav != null && nav.mounted) {
      final overlay = nav.overlay;
      if (overlay != null && overlay.context.mounted) {
        return ScaffoldMessenger.maybeOf(overlay.context);
      }
    }
    return null;
  }

  /// Shows a success snackbar (dark green).
  static void showSuccess(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    final messenger = _messengerOf(context);
    if (messenger != null) {
      messenger.showSnackBar(
        _build(
          message: message,
          backgroundColor: successBackground,
          duration: duration ?? _defaultDuration,
        ),
      );
    }
  }

  /// Shows a warning snackbar (dark pastel orange).
  static void showWarning(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    final messenger = _messengerOf(context);
    if (messenger != null) {
      messenger.showSnackBar(
        _build(
          message: message,
          backgroundColor: warningBackground,
          duration: duration ?? _defaultDuration,
        ),
      );
    }
  }

  /// Shows an error snackbar (dark pastel red). If no ScaffoldMessenger is found, shows an AlertDialog.
  /// Also prints the message to stdout so it stays visible in the terminal.
  static void showError(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    // ignore: avoid_print
    print('[ERROR] $message');
    final messenger = _messengerOf(context);
    if (messenger != null) {
      messenger.showSnackBar(
        _build(
          message: message,
          backgroundColor: errorBackground,
          duration: duration ?? _defaultDuration,
        ),
      );
    } else if (context.mounted) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  /// Short success (e.g. "Changes saved") with 2s duration.
  static void showSuccessShort(BuildContext context, String message) {
    showSuccess(context, message, duration: _shortDuration);
  }
}
