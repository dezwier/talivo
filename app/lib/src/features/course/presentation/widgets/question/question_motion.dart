import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/presentation/widgets/question/question_style.dart';

/// Pop and shake counts per tile (a choice id, a match cell, `order`, `close`), so only the tile
/// that was just tried moves. Bump them inside `setState`.
class QuestionTicks {
  final Map<String, int> _pops = {};
  final Map<String, int> _shakes = {};

  int pop(String tile) => _pops[tile] ?? 0;
  int shake(String tile) => _shakes[tile] ?? 0;
  void bumpPop(String tile) => _pops[tile] = pop(tile) + 1;
  void bumpShake(String tile) => _shakes[tile] = shake(tile) + 1;

  void clear() {
    _pops.clear();
    _shakes.clear();
  }
}

/// One-shot feedback around a question's tile or field: a pop (and with [burst] a small gold
/// burst) each time [popTick] changes, a shake each time [shakeTick] changes. Nothing moves when
/// the platform asks for reduced motion.
class QuestionFeedback extends StatefulWidget {
  const QuestionFeedback({
    super.key,
    required this.child,
    this.popTick = 0,
    this.shakeTick = 0,
    this.burst = false,
  });

  final Widget child;
  final int popTick;
  final int shakeTick;
  final bool burst;

  static const popDuration = Duration(milliseconds: 420);
  static const shakeDuration = Duration(milliseconds: 380);

  @override
  State<QuestionFeedback> createState() => _QuestionFeedbackState();
}

class _QuestionFeedbackState extends State<QuestionFeedback> with TickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(vsync: this, duration: QuestionFeedback.popDuration);
  late final AnimationController _shake =
      AnimationController(vsync: this, duration: QuestionFeedback.shakeDuration);

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void didUpdateWidget(covariant QuestionFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_still) return;
    if (widget.popTick != oldWidget.popTick) _pop.forward(from: 0);
    if (widget.shakeTick != oldWidget.shakeTick) _shake.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    _shake.dispose();
    super.dispose();
  }

  /// 1 → 1.08 → 1 with a little overshoot.
  static double _scale(double t) {
    if (t <= 0 || t >= 1) return 1;
    if (t < 0.35) return 1 + 0.08 * Curves.easeOut.transform(t / 0.35);
    return 1 + 0.08 * (1 - Curves.elasticOut.transform((t - 0.35) / 0.65));
  }

  /// A decaying side-to-side wobble, in logical pixels.
  static double _offset(double t) {
    if (t <= 0 || t >= 1) return 0;
    return math.sin(t * math.pi * 6) * 9 * (1 - t);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_pop, _shake]),
      child: widget.child,
      builder: (context, child) {
        final t = _pop.value;
        final moved = Transform.translate(
          offset: Offset(_offset(_shake.value), 0),
          child: Transform.scale(scale: _scale(t), child: child),
        );
        // Always the same tree, so the child keeps its state when the burst ends.
        final bursting = widget.burst && _pop.isAnimating;
        return CustomPaint(
          foregroundPainter: bursting ? _BurstPainter(t) : null,
          child: moved,
        );
      },
    );
  }
}

/// Twelve gold sparks flying out from the edges of the tile and fading.
class _BurstPainter extends CustomPainter {
  _BurstPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final progress = Curves.easeOutCubic.transform(t.clamp(0, 1));
    final fade = (1 - t).clamp(0.0, 1.0);
    final center = size.center(Offset.zero);
    final paint = Paint()..color = kQuestionSelectGold.withValues(alpha: fade);
    const sparks = 12;
    for (var i = 0; i < sparks; i++) {
      final angle = i * 2 * math.pi / sparks + (i.isEven ? 0.12 : -0.12);
      final dir = Offset(math.cos(angle), math.sin(angle));
      // Start on the tile's edge (an ellipse around it), fly 26 px out.
      final edge = Offset(dir.dx * size.width / 2, dir.dy * size.height / 2);
      final distance = 4 + 26 * progress;
      final p = center + edge + dir * distance;
      canvas.drawCircle(p, (i.isEven ? 3.2 : 2.2) * (1 - 0.5 * progress), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter oldDelegate) => oldDelegate.t != t;
}
