import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';

/// Locks the home drawer edge-swipe and enables thread dismiss while [enabled].
Widget talksThreadDismissScope({
  required bool enabled,
  required VoidCallback onDismiss,
  required Widget child,
}) {
  if (!enabled) return child;
  return LockScaffoldDrawerDrag(
    child: TalksThreadDismissSwipe(
      onDismiss: onDismiss,
      child: child,
    ),
  );
}

/// iOS-style left-edge swipe that slides the thread away and calls [onDismiss].
class TalksThreadDismissSwipe extends StatefulWidget {
  const TalksThreadDismissSwipe({
    super.key,
    required this.onDismiss,
    required this.child,
    this.enabled = true,
  });

  final VoidCallback onDismiss;
  final Widget child;
  final bool enabled;

  static const edgeWidth = 28.0;

  @override
  State<TalksThreadDismissSwipe> createState() =>
      _TalksThreadDismissSwipeState();
}

class _TalksThreadDismissSwipeState extends State<TalksThreadDismissSwipe>
    with SingleTickerProviderStateMixin {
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
    return Stack(
      fit: StackFit.expand,
      children: [
        Transform.translate(
          offset: Offset(sign * _visualDx, 0),
          child: Material(
            elevation: _visualDx > 0 ? 8 : 0,
            color: Theme.of(context).colorScheme.surface,
            child: widget.child,
          ),
        ),
        Positioned(
          left: _rtl ? null : 0,
          right: _rtl ? 0 : null,
          top: 0,
          bottom: 0,
          width: TalksThreadDismissSwipe.edgeWidth,
          child: GestureDetector(
            key: const ValueKey<String>('talks-thread-edge-back'),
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
