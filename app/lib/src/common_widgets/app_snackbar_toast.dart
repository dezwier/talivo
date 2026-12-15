import 'dart:async';

import 'package:flutter/material.dart';

/// What an [AppSnackbar] toast reports. Only the small leading icon carries
/// the tone; the pill itself is the same calm surface for every message.
enum AppSnackbarTone { success, neutral, warning, error }

/// Marks a bar pinned to the bottom of the screen (the home tab bar), so
/// toasts float just above it instead of on top of it.
///
/// Only counts while its route is the one on top: a pushed screen or a sheet
/// hides the bar, and the toast then sits near the bottom edge again.
class AppSnackbarBottomObstruction extends StatefulWidget {
  const AppSnackbarBottomObstruction({super.key, required this.child});

  final Widget child;

  /// Height the registered bars cover above the screen's bottom edge, or
  /// null when none is showing.
  static double? coveredHeight() {
    double? covered;
    for (final state in _AppSnackbarBottomObstructionState._live) {
      final height = state._coveredHeight();
      if (height == null) continue;
      if (covered == null || height > covered) covered = height;
    }
    return covered;
  }

  @override
  State<AppSnackbarBottomObstruction> createState() =>
      _AppSnackbarBottomObstructionState();
}

class _AppSnackbarBottomObstructionState
    extends State<AppSnackbarBottomObstruction> {
  static final Set<_AppSnackbarBottomObstructionState> _live = {};

  @override
  void initState() {
    super.initState();
    _live.add(this);
  }

  @override
  void dispose() {
    _live.remove(this);
    super.dispose();
  }

  double? _coveredHeight() {
    if (!mounted) return null;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return null;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final top = box.localToGlobal(Offset.zero).dy;
    final covered = screenHeight - top;
    return covered > 0 ? covered : null;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The toast pill: content-sized and centred, it eases up into place, stays
/// for [duration], then eases out and calls [onDismissed]. A tap dismisses it
/// early.
class AppSnackbarToast extends StatefulWidget {
  const AppSnackbarToast({
    super.key,
    required this.message,
    required this.tone,
    required this.duration,
    required this.onDismissed,
  });

  static const toastKey = ValueKey<String>('app-snackbar-toast');

  /// Gap between the toast and whatever it floats above.
  static const double gap = 12;
  static const double horizontalInset = 16;
  static const double maxWidth = 520;

  final String message;
  final AppSnackbarTone tone;
  final Duration duration;
  final VoidCallback onDismissed;

  /// Distance from the bottom of the screen: above the keyboard when it is
  /// open, else above the tab bar, else above the system inset.
  static double bottomOffset(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    final bar = AppSnackbarBottomObstruction.coveredHeight();
    final floor = bar ?? mq.viewPadding.bottom + 4;
    return (keyboard > floor ? keyboard : floor) + gap;
  }

  @override
  State<AppSnackbarToast> createState() => _AppSnackbarToastState();
}

class _AppSnackbarToastState extends State<AppSnackbarToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 200),
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  Timer? _timer;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _timer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (_leaving || !mounted) return;
    _leaving = true;
    _timer?.cancel();
    await _controller.reverse();
    if (mounted) widget.onDismissed();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final icon = _toneIcon(widget.tone);
    final ink = scheme.onInverseSurface;

    final pill = DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.4 : 0.12),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.2 : 0.06),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: EdgeInsets.fromLTRB(icon == null ? 18 : 14, 11, 18, 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: _toneColor(widget.tone, dark)),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  widget.message,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w500,
                    height: 1.3,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Semantics(
      liveRegion: true,
      container: true,
      child: GestureDetector(
        key: AppSnackbarToast.toastKey,
        behavior: HitTestBehavior.opaque,
        onTap: _dismiss,
        child: AnimatedBuilder(
          animation: _curve,
          child: pill,
          builder: (context, child) {
            final t = _curve.value;
            return Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, (1 - t) * 14),
                child: Transform.scale(
                  scale: 0.96 + 0.04 * t,
                  child: child,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

IconData? _toneIcon(AppSnackbarTone tone) {
  switch (tone) {
    case AppSnackbarTone.success:
      return Icons.check_circle_rounded;
    case AppSnackbarTone.warning:
      return Icons.warning_rounded;
    case AppSnackbarTone.error:
      return Icons.error_rounded;
    case AppSnackbarTone.neutral:
      return null;
  }
}

/// Light tones on the dark light-mode pill, deep tones on the pale dark-mode
/// pill, so the icon reads on either.
Color _toneColor(AppSnackbarTone tone, bool dark) {
  switch (tone) {
    case AppSnackbarTone.success:
      return dark ? const Color(0xFF4D7D50) : const Color(0xFFA9C99B);
    case AppSnackbarTone.warning:
      return dark ? const Color(0xFFA8682C) : const Color(0xFFEDB27A);
    case AppSnackbarTone.error:
      return dark ? const Color(0xFFA63D3D) : const Color(0xFFEE9890);
    case AppSnackbarTone.neutral:
      return Colors.transparent;
  }
}
