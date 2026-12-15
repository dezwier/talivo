import 'dart:async';

import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/app_snackbar_toast.dart';
import 'package:archipelago/src/common_widgets/viewport_clamped.dart';

export 'package:archipelago/src/common_widgets/app_snackbar_toast.dart'
    show AppSnackbarBottomObstruction, AppSnackbarToast;

/// App-wide messages: a toast near the bottom of the screen for results
/// (saved, failed, ...) and [showNeutralAt] for hints next to a tap.
///
/// Toasts go in the root overlay so they show above drawers and sheets, float
/// above the tab bar ([AppSnackbarBottomObstruction]) and the keyboard, and a
/// new one replaces the one on screen.
class AppSnackbar {
  AppSnackbar._();

  static const Duration _defaultDuration = Duration(seconds: 3);
  static const Duration _shortDuration = Duration(seconds: 2);

  static OverlayEntry? _toastEntry;

  static void _show(
    BuildContext context,
    String message,
    AppSnackbarTone tone,
    Duration? duration,
  ) {
    if (!context.mounted || message.isEmpty) return;
    final d = duration ?? _defaultDuration;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      _showFallback(context, message, tone, d);
      return;
    }
    _removeToast();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayContext) {
        final width = MediaQuery.sizeOf(overlayContext).width;
        final side = ((width - AppSnackbarToast.maxWidth) / 2)
            .clamp(AppSnackbarToast.horizontalInset, double.infinity);
        return Positioned(
          left: side,
          right: side,
          bottom: AppSnackbarToast.bottomOffset(overlayContext),
          child: Align(
            alignment: Alignment.bottomCenter,
            heightFactor: 1,
            child: AppSnackbarToast(
              message: message,
              tone: tone,
              duration: d,
              onDismissed: () {
                if (_toastEntry != entry) return;
                _removeToast();
              },
            ),
          ),
        );
      },
    );
    overlay.insert(entry);
    _toastEntry = entry;
  }

  static void _removeToast() {
    final entry = _toastEntry;
    _toastEntry = null;
    if (entry != null && entry.mounted) entry.remove();
  }

  /// Without a root overlay (never in the app itself) fall back to the
  /// nearest [ScaffoldMessenger], and for errors to a dialog.
  static void _showFallback(
    BuildContext context,
    String message,
    AppSnackbarTone tone,
    Duration duration,
  ) {
    final messenger = _messengerOf(context);
    if (messenger != null) {
      final scheme = Theme.of(context).colorScheme;
      messenger.showSnackBar(SnackBar(
        content: Text(
          message,
          style: TextStyle(color: scheme.onInverseSurface),
        ),
        backgroundColor: scheme.inverseSurface,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        duration: duration,
      ));
      return;
    }
    if (tone != AppSnackbarTone.error || !context.mounted) return;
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

  /// Something worked: a toast with a green check.
  static void showSuccess(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    _show(context, message, AppSnackbarTone.success, duration);
  }

  /// Plain information: a toast without an icon.
  static void showNeutral(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    _show(context, message, AppSnackbarTone.neutral, duration);
  }

  /// Worth a second look: a toast with an amber warning sign.
  static void showWarning(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    _show(context, message, AppSnackbarTone.warning, duration);
  }

  /// Something failed: a toast with a red mark. Also prints the message.
  static void showError(
    BuildContext context,
    String message, {
    Duration? duration,
  }) {
    if (!context.mounted) return;
    // ignore: avoid_print
    print('[ERROR] $message');
    _show(context, message, AppSnackbarTone.error, duration);
  }

  /// Short success (e.g. "Changes saved") with 2s duration.
  static void showSuccessShort(BuildContext context, String message) {
    showSuccess(context, message, duration: _shortDuration);
  }

  static OverlayEntry? _inlineEntry;

  static const inlineBadgeKey = ValueKey<String>('app-snackbar-inline');
  static const _inlineGap = 8.0;
  static const _inlineMargin = 8.0;
  static const _inlineHPad = 12.0;
  static const _inlineVPad = 8.0;

  /// Compact neutral badge next to [anchor], used for tap-local hints.
  ///
  /// Wrap the tappable widget in [AppSnackbarAnchor] so the badge follows
  /// that widget when its ancestor scrolls. Pass [preferBelow] to pin the
  /// badge under the tap instead of above it.
  static void showNeutralAt(
    BuildContext anchor, {
    required String message,
    Duration? duration,
    bool preferBelow = false,
  }) {
    if (!anchor.mounted || message.isEmpty) return;
    final overlay =
        Overlay.maybeOf(anchor) ?? Overlay.maybeOf(anchor, rootOverlay: true);
    if (overlay == null) return;

    if (_inlineEntry != null && _inlineEntry!.mounted) {
      _inlineEntry!.remove();
    }
    _inlineEntry = null;

    final theme = Theme.of(anchor);
    final link = AppSnackbarAnchor.maybeLinkOf(anchor);
    late final OverlayEntry entry;
    if (link != null) {
      entry = OverlayEntry(
        builder: (overlayContext) {
          final maxWidth = _inlineMaxWidth(
            overlayContext,
            Overlay.of(overlayContext),
          );
          return Positioned(
            left: 0,
            top: 0,
            child: CompositedTransformFollower(
              link: link,
              showWhenUnlinked: false,
              targetAnchor:
                  preferBelow ? Alignment.bottomCenter : Alignment.topCenter,
              followerAnchor:
                  preferBelow ? Alignment.topCenter : Alignment.bottomCenter,
              offset: Offset(0, preferBelow ? _inlineGap : -_inlineGap),
              child: IgnorePointer(
                child: ViewportClamped(
                  margin: _inlineMargin,
                  child: _inlineBadge(
                    theme,
                    message,
                    maxWidth: maxWidth,
                  ),
                ),
              ),
            ),
          );
        },
      );
    } else {
      final box = anchor.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final layout = _inlineLayout(
        overlay: overlay,
        anchor: anchor,
        theme: theme,
        message: message,
        box: box,
        preferBelow: preferBelow,
      );
      entry = OverlayEntry(
        builder: (_) => Positioned(
          left: layout.left,
          top: layout.top,
          width: layout.width,
          child: _inlineBadge(
            theme,
            message,
            maxWidth: layout.width,
          ),
        ),
      );
    }

    overlay.insert(entry);
    _inlineEntry = entry;
    final d = duration ?? _shortDuration;
    Future.delayed(d, () {
      if (_inlineEntry != entry) return;
      if (entry.mounted) entry.remove();
      _inlineEntry = null;
    });
  }

  static Widget _inlineBadge(
    ThemeData theme,
    String message, {
    double? maxWidth,
  }) {
    final textStyle = theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.88),
          fontWeight: FontWeight.w600,
        ) ??
        TextStyle(color: theme.colorScheme.onSurface);
    Widget content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: _inlineHPad,
        vertical: _inlineVPad,
      ),
      child: Text(
        message,
        style: textStyle,
        textAlign: TextAlign.center,
        softWrap: true,
      ),
    );
    if (maxWidth != null) {
      content = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: content,
      );
    }
    return Material(
      key: inlineBadgeKey,
      color: theme.colorScheme.surfaceContainerHighest,
      elevation: 3,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(8),
      child: content,
    );
  }

  static double _overlaySize(OverlayState overlay, {required bool width}) {
    final box = overlay.context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      return width ? box.size.width : box.size.height;
    }
    return 0;
  }

  static double _inlineMaxWidth(BuildContext context, OverlayState overlay) {
    final overlayW = _overlaySize(overlay, width: true);
    final screenW = MediaQuery.sizeOf(context).width;
    final width = overlayW > 0 ? overlayW : screenW;
    return (width - _inlineMargin * 2).clamp(0.0, width);
  }

  static ({double left, double top, double width}) _inlineLayout({
    required OverlayState overlay,
    required BuildContext anchor,
    required ThemeData theme,
    required String message,
    required RenderBox box,
    required bool preferBelow,
  }) {
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    final mq = MediaQuery.of(anchor);
    final overlayW = overlayBox?.size.width ?? mq.size.width;
    final overlayH = overlayBox?.size.height ?? mq.size.height;
    final maxBubbleW = _inlineMaxWidth(anchor, overlay);
    final textStyle = theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.88),
          fontWeight: FontWeight.w600,
        ) ??
        TextStyle(color: theme.colorScheme.onSurface);
    final textPainter = TextPainter(
      text: TextSpan(text: message, style: textStyle),
      textDirection: Directionality.of(anchor),
    )..layout(maxWidth: maxBubbleW - _inlineHPad * 2);
    final bubbleW =
        (textPainter.width + _inlineHPad * 2).clamp(0.0, maxBubbleW);
    final bubbleH = textPainter.height + _inlineVPad * 2;
    final global = box.localToGlobal(Offset.zero);
    final pos = overlayBox?.globalToLocal(global) ?? global;
    final size = box.size;
    final maxLeft = (overlayW - bubbleW - _inlineMargin).clamp(
      _inlineMargin,
      overlayW,
    );
    final left =
        (pos.dx + size.width / 2 - bubbleW / 2).clamp(_inlineMargin, maxLeft);
    final below = pos.dy + size.height + _inlineGap;
    var top = preferBelow ? below : pos.dy - bubbleH - _inlineGap;
    if (!preferBelow && top < _inlineMargin) top = below;
    final maxTop = (overlayH - bubbleH - _inlineMargin).clamp(
      _inlineMargin,
      overlayH,
    );
    top = top.clamp(_inlineMargin, maxTop);
    return (left: left, top: top, width: bubbleW);
  }
}

/// Nested overlay so [AppSnackbar.showNeutralAt] badges clip with [child]
/// instead of painting over ancestor chrome such as the top app bar.
class AppSnackbarHost extends StatefulWidget {
  const AppSnackbarHost({super.key, required this.child});

  final Widget child;

  @override
  State<AppSnackbarHost> createState() => _AppSnackbarHostState();
}

class _AppSnackbarHostState extends State<AppSnackbarHost> {
  late final OverlayEntry _entry = OverlayEntry(
    builder: (context) => widget.child,
  );

  @override
  void didUpdateWidget(covariant AppSnackbarHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _entry.markNeedsBuild();
  }

  @override
  Widget build(BuildContext context) {
    return Overlay(
      clipBehavior: Clip.hardEdge,
      initialEntries: [_entry],
    );
  }
}

/// Marks a tappable widget so [AppSnackbar.showNeutralAt] can follow it
/// when an ancestor [Scrollable] moves.
class AppSnackbarAnchor extends StatefulWidget {
  const AppSnackbarAnchor({super.key, required this.child});

  final Widget child;

  static LayerLink? maybeLinkOf(BuildContext context) {
    if (context is StatefulElement &&
        context.state is _AppSnackbarAnchorState) {
      return (context.state as _AppSnackbarAnchorState)._link;
    }
    return context
        .getInheritedWidgetOfExactType<_AppSnackbarAnchorScope>()
        ?.link;
  }

  @override
  State<AppSnackbarAnchor> createState() => _AppSnackbarAnchorState();
}

class _AppSnackbarAnchorState extends State<AppSnackbarAnchor> {
  final LayerLink _link = LayerLink();

  @override
  Widget build(BuildContext context) {
    return _AppSnackbarAnchorScope(
      link: _link,
      child: CompositedTransformTarget(
        link: _link,
        child: widget.child,
      ),
    );
  }
}

class _AppSnackbarAnchorScope extends InheritedWidget {
  const _AppSnackbarAnchorScope({
    required this.link,
    required super.child,
  });

  final LayerLink link;

  @override
  bool updateShouldNotify(_AppSnackbarAnchorScope oldWidget) =>
      link != oldWidget.link;
}
