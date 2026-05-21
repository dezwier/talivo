import 'package:flutter/material.dart';

/// Space between the lesson header row and the exercise card (input, evaluation,
/// and discovery).
const double kLessonCardTopSpacing = 8.0;

/// Lesson exercise cards omit top outer gutter so [kLessonCardTopSpacing] is the
/// only gap below the header.
const EdgeInsets kLessonDictionaryCardOuterPadding = EdgeInsets.only(bottom: 10);

/// Close / cloze-free exercises share this layout: input and evaluation phases
/// use a bounded-height [Column] with an [Expanded] card region so flip/shadow
/// overflow is not clipped by a scroll viewport.
class ClozeExercisePhaseLayout extends StatelessWidget {
  const ClozeExercisePhaseLayout({
    super.key,
    required this.showEvaluationOnly,
    this.inputTopSpacing = kLessonCardTopSpacing,
    required this.inputCardHorizontalPadding,
    required this.inputCard,
    this.evaluationTopSpacing = kLessonCardTopSpacing,
    this.evaluationCard,
    this.evaluationActions,
    this.evaluationBottomPadding = 16,
    this.inputActions,
    this.inputBottomPadding = 8,
  });

  final bool showEvaluationOnly;
  final double inputTopSpacing;
  final double inputCardHorizontalPadding;
  final Widget inputCard;
  final double evaluationTopSpacing;
  final Widget? evaluationCard;
  final Widget? evaluationActions;
  final double evaluationBottomPadding;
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
          if (evaluationActions != null) evaluationActions!,
          if (evaluationActions != null)
            SizedBox(height: evaluationBottomPadding),
        ],
      );
    }
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showInputActions = inputActions != null && !keyboardOpen;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: inputTopSpacing),
        _expandedCardRegion(
          horizontalPadding: inputCardHorizontalPadding,
          card: inputCard,
        ),
        if (showInputActions) inputActions!,
        SizedBox(height: showInputActions ? inputBottomPadding : 0),
      ],
    );
  }
}
