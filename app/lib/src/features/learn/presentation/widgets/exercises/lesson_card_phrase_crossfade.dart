import 'package:flutter/material.dart';

/// Crossfades lesson card phrase content (input → evaluation) without swapping
/// dictionary chrome or face layout.
class LessonCardPhraseCrossfade extends StatelessWidget {
  const LessonCardPhraseCrossfade({
    super.key,
    required this.showEvaluation,
    required this.inputChild,
    required this.evaluationChild,
    this.duration = const Duration(milliseconds: 240),
  });

  final bool showEvaluation;
  final Widget inputChild;
  final Widget evaluationChild;
  final Duration duration;

  /// Full-width lane so [Text.rich] with [TextAlign.center] centers like input.
  static Widget _phraseLane(Widget child) {
    return SizedBox(
      width: double.infinity,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedCrossFade(
      firstChild: _phraseLane(inputChild),
      secondChild: _phraseLane(evaluationChild),
      crossFadeState:
          showEvaluation ? CrossFadeState.showSecond : CrossFadeState.showFirst,
      duration: duration,
      firstCurve: Curves.easeOut,
      secondCurve: Curves.easeIn,
      sizeCurve: Curves.easeInOutCubic,
      alignment: Alignment.topCenter,
    );
  }
}
