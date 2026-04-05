import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Horizontal swipe toward "back" pops the nested route; drag offset follows the finger and
/// eases back if the threshold is not met.
class GrammarArticleInlineDragPop extends StatefulWidget {
  const GrammarArticleInlineDragPop({
    super.key,
    required this.onPop,
    required this.child,
  });

  final VoidCallback onPop;
  final Widget child;

  @override
  State<GrammarArticleInlineDragPop> createState() =>
      _GrammarArticleInlineDragPopState();
}

class _GrammarArticleInlineDragPopState extends State<GrammarArticleInlineDragPop>
    with SingleTickerProviderStateMixin {
  double _dragTowardBack = 0;
  double _visualDx = 0;
  double _snapFrom = 0;
  late AnimationController _snapController;

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _snapController.addListener(_onSnapTick);
  }

  void _onSnapTick() {
    if (!mounted) return;
    setState(() {
      final t = Curves.easeOutCubic.transform(_snapController.value);
      _visualDx = lerpDouble(_snapFrom, 0, t) ?? 0;
    });
  }

  @override
  void dispose() {
    _snapController.removeListener(_onSnapTick);
    _snapController.dispose();
    super.dispose();
  }

  double _maxDx(BuildContext context) => MediaQuery.sizeOf(context).width;

  void _stopSnap() {
    if (_snapController.isAnimating) {
      _snapController.stop();
    }
  }

  void _snapBack() {
    _snapFrom = _visualDx;
    if (_snapFrom <= 0) return;
    final w = MediaQuery.sizeOf(context).width;
    final ms = (220 * _snapFrom / w).round().clamp(120, 360);
    _snapController.duration = Duration(milliseconds: ms);
    _snapController
      ..reset()
      ..forward();
  }

  void _handleEnd(DragEndDetails details) {
    final width = MediaQuery.sizeOf(context).width;
    final v = details.primaryVelocity ?? 0;
    const velThreshold = 400.0;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final fastEnough = rtl ? v < -velThreshold : v > velThreshold;
    final farEnough =
        _visualDx > width * 0.22 || _dragTowardBack > width * 0.18;
    if (fastEnough || farEnough) {
      widget.onPop();
    } else {
      _snapBack();
    }
    _dragTowardBack = 0;
  }

  void _handleCancel() {
    _dragTowardBack = 0;
    if (_visualDx > 0) {
      _snapBack();
    }
  }

  double _offsetSign() {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return rtl ? -1.0 : 1.0;
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final maxDx = _maxDx(context);
    return Transform.translate(
      offset: Offset(_offsetSign() * _visualDx, 0),
      child: GestureDetector(
        dragStartBehavior: DragStartBehavior.start,
        onHorizontalDragStart: (_) {
          _stopSnap();
          _dragTowardBack = 0;
        },
        onHorizontalDragUpdate: (details) {
          _stopSnap();
          final d = details.primaryDelta ?? 0;
          if (rtl) {
            if (d < 0) {
              _dragTowardBack += -d;
              setState(() {
                _visualDx = (_visualDx - d).clamp(0.0, maxDx);
              });
            }
          } else {
            if (d > 0) {
              _dragTowardBack += d;
              setState(() {
                _visualDx = (_visualDx + d).clamp(0.0, maxDx);
              });
            }
          }
        },
        onHorizontalDragEnd: _handleEnd,
        onHorizontalDragCancel: _handleCancel,
        behavior: HitTestBehavior.deferToChild,
        child: widget.child,
      ),
    );
  }
}
