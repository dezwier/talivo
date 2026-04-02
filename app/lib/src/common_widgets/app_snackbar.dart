import 'dart:async';

import 'package:flutter/material.dart';

/// Central snackbar styling: floating, consistent colors for success/warning/error.
/// Shows messages in the root overlay so they appear above drawers and sheets.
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
  static SnackBar _buildSnackBar({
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

  /// Shows a snackbar-style message in the root overlay so it appears above drawers/sheets.
  static void _showInRootOverlay(
    BuildContext context, {
    required String message,
    required Color backgroundColor,
    required Duration duration,
  }) {
    if (!context.mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned(
        left: _margin.left,
        right: _margin.right,
        bottom: bottomPadding + _margin.bottom,
        child: Material(
          color: Colors.transparent,
          child: Card(
            margin: EdgeInsets.zero,
            color: backgroundColor,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Text(
                message,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    Future.delayed(duration, () {
      entry.remove();
    });
  }

  /// Finds a ScaffoldMessenger for fallback when root overlay is unavailable.
  static ScaffoldMessengerState? _messengerOf(BuildContext context) {
    if (!context.mounted) return null;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) return messenger;
    final nav = Navigator.maybeOf(context, rootNavigator: true);
    if (nav != null && nav.mounted) {
      final overlay = nav.overlay;
      if (overlay != null && overlay.context.mounted) {
        return ScaffoldMessenger.maybeOf(overlay.context);
      }
    }
    return null;
  }

  /// Shows a success snackbar (dark green). Prefers root overlay so it appears above drawers.
  static void showSuccess(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    if (!context.mounted) return;
    final d = duration ?? _defaultDuration;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay != null) {
      _showInRootOverlay(
        context,
        message: message,
        backgroundColor: successBackground,
        duration: d,
      );
    } else {
      final messenger = _messengerOf(context);
      if (messenger != null) {
        messenger.showSnackBar(_buildSnackBar(
          message: message,
          backgroundColor: successBackground,
          duration: d,
        ));
      }
    }
  }

  /// Shows a warning snackbar (dark pastel orange). Prefers root overlay so it appears above drawers.
  static void showWarning(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    if (!context.mounted) return;
    final d = duration ?? _defaultDuration;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay != null) {
      _showInRootOverlay(
        context,
        message: message,
        backgroundColor: warningBackground,
        duration: d,
      );
    } else {
      final messenger = _messengerOf(context);
      if (messenger != null) {
        messenger.showSnackBar(_buildSnackBar(
          message: message,
          backgroundColor: warningBackground,
          duration: d,
        ));
      }
    }
  }

  /// Shows an error snackbar (dark pastel red). Prefers root overlay so it appears above drawers.
  /// Also prints the message to stdout. If no overlay and no messenger, shows an AlertDialog.
  static void showError(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    if (!context.mounted) return;
    // ignore: avoid_print
    print('[ERROR] $message');
    final d = duration ?? _defaultDuration;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay != null) {
      _showInRootOverlay(
        context,
        message: message,
        backgroundColor: errorBackground,
        duration: d,
      );
      return;
    }
    final messenger = _messengerOf(context);
    if (messenger != null) {
      messenger.showSnackBar(_buildSnackBar(
        message: message,
        backgroundColor: errorBackground,
        duration: d,
      ));
      return;
    }
    if (context.mounted) {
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
