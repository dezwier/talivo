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
                child: _ViewportClamped(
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

/// Shifts [child] so its painted bounds stay inside the nearest overlay.
class _ViewportClamped extends StatefulWidget {
  const _ViewportClamped({
    required this.child,
    required this.margin,
  });

  final Widget child;
  final double margin;

  @override
  State<_ViewportClamped> createState() => _ViewportClampedState();
}

class _ViewportClampedState extends State<_ViewportClamped> {
  Offset _shift = Offset.zero;
  bool _didClamp = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _clampToOverlay());
  }

  void _clampToOverlay() {
    if (!mounted || _didClamp) return;
    _didClamp = true;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final overlay = Overlay.maybeOf(context);
    final overlayBox = overlay?.context.findRenderObject() as RenderBox?;
    final origin = overlayBox?.localToGlobal(Offset.zero) ?? Offset.zero;
    final viewSize = overlayBox?.size ?? MediaQuery.sizeOf(context);
    final local = box.localToGlobal(Offset.zero) - origin;
    final size = box.size;
    final margin = widget.margin;
    var dx = 0.0;
    var dy = 0.0;
    if (size.width >= viewSize.width - margin * 2) {
      dx = margin - local.dx;
    } else if (local.dx < margin) {
      dx = margin - local.dx;
    } else if (local.dx + size.width > viewSize.width - margin) {
      dx = viewSize.width - margin - (local.dx + size.width);
    }
    if (size.height >= viewSize.height - margin * 2) {
      dy = margin - local.dy;
    } else if (local.dy < margin) {
      dy = margin - local.dy;
    } else if (local.dy + size.height > viewSize.height - margin) {
      dy = viewSize.height - margin - (local.dy + size.height);
    }
    if (dx != 0 || dy != 0) {
      setState(() => _shift = Offset(dx, dy));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: _shift,
      child: widget.child,
    );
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
