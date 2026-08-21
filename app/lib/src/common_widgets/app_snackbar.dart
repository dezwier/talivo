import 'dart:async';

import 'package:flutter/material.dart';

/// Central snackbar styling: floating, consistent colors for success, warning, error, and neutral.
/// Shows messages in the root overlay so they appear above drawers and sheets.
class AppSnackbar {
  AppSnackbar._();

  /// Pastel dark green (same as profile charts / card creation success).
  static const Color successBackground = Color(0xFF6B8E5A);

  /// Dark pastel orange for warnings.
  static const Color warningBackground = Color(0xFFB87D4A);

  /// Dark pastel red for errors.
  static const Color errorBackground = Color(0xFF8B4A4A);

  /// Matches Material 3 [FloatingActionButton.small] (dictionary hub FABs).
  static const double _fabSmallCornerRadius = 12;
  static const double _fabSmallMinHeight = 40;

  static const double _horizontalInset = 16;

  static const Duration _defaultDuration = Duration(seconds: 3);
  static const Duration _shortDuration = Duration(seconds: 2);

  static const Color _onTintedSnackForeground = Colors.white;

  /// Default-like bottom inset for floating snackbars.
  static double _bottomClearance(BuildContext context) {
    return MediaQuery.viewPaddingOf(context).bottom + 16;
  }

  static EdgeInsets _floatingSnackMargin(BuildContext context) {
    return EdgeInsets.fromLTRB(
      _horizontalInset,
      48,
      _horizontalInset,
      _bottomClearance(context),
    );
  }

  static ShapeBorder get _fabLikeShape => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_fabSmallCornerRadius),
      );

  static SnackBar _buildSnackBar(
    BuildContext context, {
    required String message,
    required Color backgroundColor,
    required Color foregroundColor,
    Duration? duration,
  }) {
    return SnackBar(
      content: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _fabSmallMinHeight),
        child: Align(
          alignment: Alignment.center,
          child: SizedBox(
            width: double.infinity,
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: foregroundColor),
            ),
          ),
        ),
      ),
      backgroundColor: backgroundColor,
      behavior: SnackBarBehavior.floating,
      margin: _floatingSnackMargin(context),
      shape: _fabLikeShape,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      duration: duration ?? _defaultDuration,
    );
  }

  /// Shows a snackbar-style message in the root overlay so it appears above drawers/sheets.
  static void _showInRootOverlay(
    BuildContext context, {
    required String message,
    required Color backgroundColor,
    required Color foregroundColor,
    required Duration duration,
  }) {
    if (!context.mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final theme = Theme.of(context);
    final bottom = _bottomClearance(context);
    const right = _horizontalInset;
    final elevation = theme.floatingActionButtonTheme.elevation ?? 3.0;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned(
        left: _horizontalInset,
        right: right,
        bottom: bottom,
        child: Material(
          color: backgroundColor,
          elevation: elevation,
          borderRadius: BorderRadius.circular(_fabSmallCornerRadius),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _fabSmallMinHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Align(
                alignment: Alignment.center,
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: foregroundColor,
                      fontSize: theme.textTheme.bodyMedium?.fontSize,
                      height: theme.textTheme.bodyMedium?.height,
                    ),
                  ),
                ),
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
        foregroundColor: _onTintedSnackForeground,
        duration: d,
      );
    } else {
      final messenger = _messengerOf(context);
      if (messenger != null) {
        messenger.showSnackBar(_buildSnackBar(
          context,
          message: message,
          backgroundColor: successBackground,
          foregroundColor: _onTintedSnackForeground,
          duration: d,
        ));
      }
    }
  }

  /// Neutral snackbar (surface + on-surface).
  static void showNeutral(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    if (!context.mounted) return;
    final theme = Theme.of(context);
    final bg = theme.colorScheme.surfaceContainerHighest;
    final fg = theme.colorScheme.onSurface;
    final d = duration ?? _defaultDuration;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay != null) {
      _showInRootOverlay(
        context,
        message: message,
        backgroundColor: bg,
        foregroundColor: fg,
        duration: d,
      );
    } else {
      final messenger = _messengerOf(context);
      if (messenger != null) {
        messenger.showSnackBar(_buildSnackBar(
          context,
          message: message,
          backgroundColor: bg,
          foregroundColor: fg,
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
        foregroundColor: _onTintedSnackForeground,
        duration: d,
      );
    } else {
      final messenger = _messengerOf(context);
      if (messenger != null) {
        messenger.showSnackBar(_buildSnackBar(
          context,
          message: message,
          backgroundColor: warningBackground,
          foregroundColor: _onTintedSnackForeground,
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
        foregroundColor: _onTintedSnackForeground,
        duration: d,
      );
      return;
    }
    final messenger = _messengerOf(context);
    if (messenger != null) {
      messenger.showSnackBar(_buildSnackBar(
        context,
        message: message,
        backgroundColor: errorBackground,
        foregroundColor: _onTintedSnackForeground,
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

  static OverlayEntry? _inlineEntry;

  static const inlineBadgeKey = ValueKey<String>('app-snackbar-inline');

  /// Compact neutral badge next to [anchor], used for tap-local hints.
  static void showNeutralAt(
    BuildContext anchor, {
    required String message,
    Duration? duration,
  }) {
    if (!anchor.mounted || message.isEmpty) return;
    final overlay = Overlay.maybeOf(anchor, rootOverlay: true);
    if (overlay == null) return;
    final box = anchor.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;

    if (_inlineEntry != null && _inlineEntry!.mounted) {
      _inlineEntry!.remove();
    }
    _inlineEntry = null;

    final theme = Theme.of(anchor);
    final mq = MediaQuery.of(anchor);
    final screenW = mq.size.width;
    final maxBubbleW = (screenW * 0.78).clamp(160.0, 320.0);
    const horizontalPad = 12.0;
    const verticalPad = 8.0;
    final textStyle = theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.88),
          fontWeight: FontWeight.w600,
        ) ??
        TextStyle(color: theme.colorScheme.onSurface);

    final textPainter = TextPainter(
      text: TextSpan(text: message, style: textStyle),
      textDirection: Directionality.of(anchor),
      maxLines: 4,
    )..layout(maxWidth: maxBubbleW - horizontalPad * 2);

    final bubbleW =
        (textPainter.width + horizontalPad * 2).clamp(0.0, maxBubbleW);
    final bubbleH = textPainter.height + verticalPad * 2;

    final pos = box.localToGlobal(Offset.zero);
    final size = box.size;
    final left = (pos.dx + size.width / 2 - bubbleW / 2)
        .clamp(8.0, screenW - bubbleW - 8.0);
    const gap = 8.0;
    var top = pos.dy - bubbleH - gap;
    final minTop = mq.padding.top + 8.0;
    if (top < minTop) {
      top = pos.dy + size.height + gap;
    }

    final d = duration ?? _shortDuration;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned(
        left: left,
        top: top,
        width: bubbleW,
        child: Material(
          key: inlineBadgeKey,
          color: theme.colorScheme.surfaceContainerHighest,
          elevation: 3,
          shadowColor: Colors.black.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: horizontalPad,
              vertical: verticalPad,
            ),
            child: Text(
              message,
              style: textStyle,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    _inlineEntry = entry;
    Future.delayed(d, () {
      if (_inlineEntry != entry) return;
      if (entry.mounted) entry.remove();
      _inlineEntry = null;
    });
  }
}
