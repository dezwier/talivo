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

  /// [DictionaryScreenBody] FAB: `right: 12`, [FloatingActionButton.small] width 40, tight gap to snackbar.
  static const double _dictionaryHubFabRight = 28;
  static const double _dictionaryHubFabColumnWidth = 40;
  static const double _dictionaryHubSnackFabGap = 0;

  /// Total `Positioned.right` / SnackBar margin so the snack ends left of the FAB column.
  static double get _dictionaryHubSnackRightReserve =>
      _dictionaryHubFabRight +
      _dictionaryHubFabColumnWidth +
      _dictionaryHubSnackFabGap;

  static const Duration _defaultDuration = Duration(seconds: 3);
  static const Duration _shortDuration = Duration(seconds: 2);

  static const Color _onTintedSnackForeground = Colors.white;

  /// Distance from the physical bottom of the screen so the bar clears the app bottom bar.
  static double _bottomClearance(BuildContext context) {
    return MediaQuery.viewPaddingOf(context).bottom +
        kBottomNavigationBarHeight +
        22;
  }

  /// Bottom edge aligned with [DictionaryScreenBody] FAB column (`bottom: padding.bottom + 12`
  /// on the body stack): same baseline as [_bottomClearance] plus a bump for the app tab
  /// bar being taller than [kBottomNavigationBarHeight] (Cupertino / padded nav).
  static double _dictionaryHubFabAlignedBottom(BuildContext context) {
    return _bottomClearance(context) + 20;
  }

  static EdgeInsets _floatingSnackMargin(BuildContext context) {
    return EdgeInsets.fromLTRB(
      _horizontalInset,
      48,
      _horizontalInset,
      _bottomClearance(context),
    );
  }

  static EdgeInsets _dictionaryHubFabSnackMargin(BuildContext context) {
    return EdgeInsets.fromLTRB(
      _horizontalInset,
      48,
      _dictionaryHubSnackRightReserve,
      _dictionaryHubFabAlignedBottom(context),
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
    bool dictionaryHubFabLayout = false,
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
      margin: dictionaryHubFabLayout
          ? _dictionaryHubFabSnackMargin(context)
          : _floatingSnackMargin(context),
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
    bool dictionaryHubFabLayout = false,
  }) {
    if (!context.mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final theme = Theme.of(context);
    final bottom = dictionaryHubFabLayout
        ? _dictionaryHubFabAlignedBottom(context)
        : _bottomClearance(context);
    final right = dictionaryHubFabLayout
        ? _dictionaryHubSnackRightReserve
        : _horizontalInset;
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

  /// Same colors as dictionary hub [FloatingActionButton.small] (surface + on-surface).
  ///
  /// When [dictionaryHubFabLayout] is true, positions like [DictionaryScreenBody] FABs:
  /// same bottom inset as `bottom: padding.bottom + 12` plus tab bar, and leaves the right
  /// column clear for the FAB stack (`right: 12` + 40px FAB + gap).
  static void showNeutral(
    BuildContext context,
    String message, {
    Duration? duration,
    bool dictionaryHubFabLayout = false,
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
        dictionaryHubFabLayout: dictionaryHubFabLayout,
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
          dictionaryHubFabLayout: dictionaryHubFabLayout,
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
}
