import 'package:flutter/material.dart';

/// Space between the lesson header row and the exercise card (input, evaluation,
/// and discovery).
const double kLessonCardTopSpacing = 8.0;

/// Lesson exercise cards omit top outer gutter so [kLessonCardTopSpacing] is the
/// only gap below the header.
const EdgeInsets kLessonDictionaryCardOuterPadding =
    EdgeInsets.only(bottom: 10);

/// Close / cloze-free exercises share this layout: input and evaluation phases
/// use a bounded-height [Column] with an [Expanded] card region so flip/shadow
/// overflow is not clipped by a scroll viewport.
///
/// Pass the same [card] instance for input and evaluation so the dictionary
/// shell (image, measured height) stays mounted across the phase change.
class ClozeExercisePhaseLayout extends StatelessWidget {
  const ClozeExercisePhaseLayout({
    super.key,
    required this.showEvaluationOnly,
    this.topSpacing = kLessonCardTopSpacing,
    required this.cardHorizontalPadding,
    required this.card,
    this.bottomActions,
    this.evaluationBottomPadding = 16,
    this.inputBottomPadding = 8,
  });

  final bool showEvaluationOnly;
  final double topSpacing;
  final double cardHorizontalPadding;
  final Widget card;
  final Widget? bottomActions;
  final double evaluationBottomPadding;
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
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showBottomActions = bottomActions != null && !keyboardOpen;
    final bottomPadding =
        showEvaluationOnly ? evaluationBottomPadding : inputBottomPadding;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: topSpacing),
        _expandedCardRegion(
          horizontalPadding: cardHorizontalPadding,
          card: card,
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 160),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: child),
          layoutBuilder: (currentChild, previousChildren) => Stack(
            alignment: Alignment.topCenter,
            clipBehavior: Clip.none,
            children: [
              ...previousChildren,
              if (currentChild != null) currentChild,
            ],
          ),
          child: showBottomActions
              ? KeyedSubtree(
                  key: ValueKey<String>(
                    showEvaluationOnly ? 'eval_actions' : 'input_actions',
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      bottomActions!,
                      SizedBox(height: bottomPadding),
                    ],
                  ),
                )
              : const SizedBox.shrink(key: ValueKey<String>('no_actions')),
        ),
      ],
    );
  }
}
