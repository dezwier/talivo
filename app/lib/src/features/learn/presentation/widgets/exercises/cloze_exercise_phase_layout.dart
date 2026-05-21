import 'package:flutter/material.dart';

/// Close / cloze-free exercises share this layout: input and evaluation phases
/// use a bounded-height [Column] with an [Expanded] card region so flip/shadow
/// overflow is not clipped by a scroll viewport.
class ClozeExercisePhaseLayout extends StatelessWidget {
  const ClozeExercisePhaseLayout({
    super.key,
    required this.showEvaluationOnly,
    required this.inputTopSpacing,
    required this.inputCardHorizontalPadding,
    required this.inputCard,
    this.evaluationTopSpacing = 8,
    this.evaluationCard,
    this.inputActions,
    this.inputBottomPadding = 8,
  });

  final bool showEvaluationOnly;
  final double inputTopSpacing;
  final double inputCardHorizontalPadding;
  final Widget inputCard;
  final double evaluationTopSpacing;
  final Widget? evaluationCard;
  final Widget? inputActions;
  final double inputBottomPadding;

  Widget _expandedCardRegion({
    required double horizontalPadding,
    required Widget card,
  }) {
    return Expanded(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth;
            final maxH = constraints.maxHeight;
            if (maxW <= 0 || maxH <= 0) {
              return const SizedBox.shrink();
            }
            // Do not wrap in [ClipRRect]: shells apply their own rounded clips and an
            // outer clip would cut off [BoxShadow] like hub dictionary cards.
            return SizedBox(
              width: maxW,
              height: maxH,
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: maxW,
                  child: card,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (showEvaluationOnly) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: evaluationTopSpacing),
          _expandedCardRegion(
            horizontalPadding: inputCardHorizontalPadding,
            card: evaluationCard ?? const SizedBox.shrink(),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: inputTopSpacing),
        _expandedCardRegion(
          horizontalPadding: inputCardHorizontalPadding,
          card: inputCard,
        ),
        if (inputActions != null) inputActions!,
        SizedBox(height: inputBottomPadding),
      ],
    );
  }
}
