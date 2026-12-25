import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/features/shared/domain/study_mode.dart';

/// A swipe in from a side edge of the home moves to the mode beside the current one, in the
/// order of the top bar's switch ([modes]: Symbols, Words, Rules): from the left edge to the one
/// before, from the right edge to the one after. Taps and scrolling pass through the edges.
/// Off ([enabled] false) while something over the home owns the edges (a lesson, the full
/// cards: `LockScaffoldDrawerDrag`).
class StudyModeEdgeSwipe extends StatelessWidget {
  const StudyModeEdgeSwipe({
    super.key,
    required this.mode,
    required this.modes,
    required this.onChanged,
    required this.child,
    this.enabled = true,
  });

  final StudyMode mode;
  final List<StudyMode> modes;
  final ValueChanged<StudyMode> onChanged;
  final Widget child;
  final bool enabled;

  static const edgeWidth = 24.0;
  static const leftKey = 'study-mode-edge-left';
  static const rightKey = 'study-mode-edge-right';

  void _step(int by) {
    final index = modes.indexOf(mode) + by;
    if (index >= 0 && index < modes.length) onChanged(modes[index]);
  }

  @override
  Widget build(BuildContext context) {
    final at = modes.indexOf(mode);
    if (!enabled || at < 0) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (at > 0)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: edgeWidth,
            child: _Edge(key: const ValueKey<String>(leftKey), inward: 1, onSwipe: () => _step(-1)),
          ),
        if (at < modes.length - 1)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: edgeWidth,
            child: _Edge(key: const ValueKey<String>(rightKey), inward: -1, onSwipe: () => _step(1)),
          ),
      ],
    );
  }
}

/// One edge: a horizontal drag that goes [inward] (1: to the right, -1: to the left) far or fast
/// enough is a swipe.
class _Edge extends StatefulWidget {
  const _Edge({super.key, required this.inward, required this.onSwipe});

  final double inward;
  final VoidCallback onSwipe;

  @override
  State<_Edge> createState() => _EdgeState();
}

class _EdgeState extends State<_Edge> {
  static const _distance = 48.0;
  static const _velocity = 300.0;

  double _moved = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      dragStartBehavior: DragStartBehavior.start,
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _moved = 0,
      onHorizontalDragUpdate: (details) => _moved += (details.primaryDelta ?? 0) * widget.inward,
      onHorizontalDragEnd: (details) {
        final speed = (details.primaryVelocity ?? 0) * widget.inward;
        if (_moved >= _distance || (_moved > 0 && speed >= _velocity)) widget.onSwipe();
      },
    );
  }
}
