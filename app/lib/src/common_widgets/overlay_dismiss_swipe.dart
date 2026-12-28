import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';

/// Locks the home drawer edge-swipe and slides [child] away to reveal whatever
/// is painted behind it (keep that underlay in the tree — do not Offstage it).
Widget overlayDismissScope({
  required bool enabled,
  required VoidCallback onDismiss,
  required Widget child,
  Widget? underlay,
  Key? edgeKey,
  bool opaque = true,
}) {
  if (!enabled) return child;
  return LockScaffoldDrawerDrag(
    child: OverlayDismissSwipe(
      onDismiss: onDismiss,
      underlay: underlay,
      edgeKey: edgeKey,
      opaque: opaque,
      child: child,
    ),
  );
}

/// iOS-style left-edge swipe that slides the overlay away and calls [onDismiss].
///
/// The parent must keep the destination screen mounted and painted underneath
/// this widget. An optional [underlay] is drawn inside this stack when the
/// overlay is an in-place pager (e.g. previous article chapter).
class OverlayDismissSwipe extends StatefulWidget {
  const OverlayDismissSwipe({
    super.key,
    required this.onDismiss,
    required this.child,
    this.underlay,
    this.enabled = true,
    this.edgeKey,
    this.opaque = true,
  });

  /// False: the overlay paints its own ground, and what lies under it may show through
  /// (full cards opening out of their grid).
  final bool opaque;

  final VoidCallback onDismiss;
  final Widget child;
  final Widget? underlay;
  final bool enabled;
  final Key? edgeKey;

  static const edgeWidth = 28.0;

  @override
  State<OverlayDismissSwipe> createState() => _OverlayDismissSwipeState();
}

class _OverlayDismissSwipeState extends State<OverlayDismissSwipe> with SingleTickerProviderStateMixin {
  static const _distanceFraction = 0.22;
  static const _velocityThreshold = 400.0;

  double _visualDx = 0;
  double _snapFrom = 0;
  double _snapTo = 0;
  var _fromEdge = false;
  var _commitOnSnapEnd = false;
  late AnimationController _snapController;

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _snapController.addListener(_onSnapTick);
    _snapController.addStatusListener(_onSnapStatus);
  }

  void _onSnapTick() {
    if (!mounted) return;
    setState(() {
      final t = Curves.easeOutCubic.transform(_snapController.value);
      _visualDx = lerpDouble(_snapFrom, _snapTo, t) ?? 0;
    });
  }

  void _onSnapStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_commitOnSnapEnd) return;
    _commitOnSnapEnd = false;
    _visualDx = 0;
    widget.onDismiss();
  }

  @override
  void dispose() {
    _snapController.removeListener(_onSnapTick);
    _snapController.removeStatusListener(_onSnapStatus);
    _snapController.dispose();
    super.dispose();
  }

  double _maxDx(BuildContext context) => MediaQuery.sizeOf(context).width;

  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  void _stopSnap() {
    if (_snapController.isAnimating) {
      _snapController.stop();
    }
    _commitOnSnapEnd = false;
  }

  void _animateTo(double target, {required bool commit}) {
    _snapFrom = _visualDx;
    _snapTo = target;
    if ((_snapFrom - _snapTo).abs() < 0.5) {
      if (commit) {
        _visualDx = 0;
        widget.onDismiss();
      }
      return;
    }
    final w = _maxDx(context);
    final ms = (240 * (_snapFrom - _snapTo).abs() / w).round().clamp(120, 360);
    _commitOnSnapEnd = commit;
    _snapController.duration = Duration(milliseconds: ms);
    _snapController
      ..reset()
      ..forward();
  }

  void _snapBack() {
    if (_visualDx <= 0) return;
    _animateTo(0, commit: false);
  }

  void _completeDismiss() {
    _animateTo(_maxDx(context), commit: true);
  }

  void _handleEnd(DragEndDetails details) {
    if (!_fromEdge) return;
    final width = _maxDx(context);
    final v = details.primaryVelocity ?? 0;
    final fastEnough = _rtl ? v < -_velocityThreshold : v > _velocityThreshold;
    final farEnough = _visualDx > width * _distanceFraction;
    if (fastEnough || farEnough) {
      _completeDismiss();
    } else {
      _snapBack();
    }
    _fromEdge = false;
  }

  void _handleCancel() {
    _fromEdge = false;
    if (_visualDx > 0) {
      _snapBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final maxDx = _maxDx(context);
    final sign = _rtl ? -1.0 : 1.0;
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.underlay != null)
          Positioned.fill(
            child: Offstage(
              offstage: _visualDx <= 0,
              child: Material(
                color: scheme.surface,
                child: IgnorePointer(child: widget.underlay),
              ),
            ),
          ),
        Transform.translate(
          offset: Offset(sign * _visualDx, 0),
          child: widget.opaque
              ? Material(
                  elevation: _visualDx > 0 ? 8 : 0,
                  color: scheme.surface,
                  child: widget.child,
                )
              : widget.child,
        ),
        Positioned(
          left: _rtl ? null : 0,
          right: _rtl ? 0 : null,
          top: 0,
          bottom: 0,
          width: OverlayDismissSwipe.edgeWidth,
          child: GestureDetector(
            key: widget.edgeKey ?? const ValueKey<String>('overlay-dismiss-edge-back'),
            dragStartBehavior: DragStartBehavior.start,
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) {
              _stopSnap();
              _fromEdge = true;
            },
            onHorizontalDragUpdate: (details) {
              if (!_fromEdge) return;
              _stopSnap();
              final d = details.primaryDelta ?? 0;
              if (_rtl) {
                if (d < 0) {
                  setState(() {
                    _visualDx = (_visualDx - d).clamp(0.0, maxDx);
                  });
                }
              } else if (d > 0) {
                setState(() {
                  _visualDx = (_visualDx + d).clamp(0.0, maxDx);
                });
              }
            },
            onHorizontalDragEnd: _handleEnd,
            onHorizontalDragCancel: _handleCancel,
          ),
        ),
      ],
    );
  }
}

/// A swipe in from the left edge that asks to close ([onClose]) and moves nothing itself: for an
/// overlay that closes with a motion of its own (full cards going back into their small cards).
/// It asks once, as soon as the finger has come [distance] in, and locks the home drawer's edge.
class EdgeSwipeClose extends StatefulWidget {
  const EdgeSwipeClose({super.key, required this.onClose, required this.child});

  final VoidCallback onClose;
  final Widget child;

  /// How far in the finger comes before the overlay closes.
  static const distance = 24.0;
  static const edgeKey = 'edge-swipe-close';

  @override
  State<EdgeSwipeClose> createState() => _EdgeSwipeCloseState();
}

class _EdgeSwipeCloseState extends State<EdgeSwipeClose> {
  double _dx = 0;
  var _asked = false;

  void _update(DragUpdateDetails details) {
    if (_asked) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    _dx += (details.primaryDelta ?? 0) * (rtl ? -1 : 1);
    if (_dx < EdgeSwipeClose.distance) return;
    _asked = true;
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return LockScaffoldDrawerDrag(
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned(
            left: rtl ? null : 0,
            right: rtl ? 0 : null,
            top: 0,
            bottom: 0,
            width: OverlayDismissSwipe.edgeWidth,
            child: GestureDetector(
              key: const ValueKey<String>(EdgeSwipeClose.edgeKey),
              dragStartBehavior: DragStartBehavior.start,
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (_) {
                _dx = 0;
                _asked = false;
              },
              onHorizontalDragUpdate: _update,
            ),
          ),
        ],
      ),
    );
  }
}
