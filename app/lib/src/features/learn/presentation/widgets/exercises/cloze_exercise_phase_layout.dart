import 'package:flutter/material.dart';

/// Close / cloze-free exercises share this layout: input phase uses a bounded-height
/// [Column] with an [Expanded] card region (compresses image above keyboard);
/// evaluation phase scrolls when content is tall.
class ClozeExercisePhaseLayout extends StatelessWidget {
  const ClozeExercisePhaseLayout({
    super.key,
    required this.showEvaluationOnly,
    required this.evaluationScrollChild,
    required this.inputTopSpacing,
    required this.inputCardHorizontalPadding,
    required this.inputCard,
    this.inputActions,
    this.inputBottomPadding = 8,
  });

  final bool showEvaluationOnly;
  final Widget evaluationScrollChild;
  final double inputTopSpacing;
  final double inputCardHorizontalPadding;
  final Widget inputCard;
  final Widget? inputActions;
  final double inputBottomPadding;

  @override
  Widget build(BuildContext context) {
    if (showEvaluationOnly) {
      return SingleChildScrollView(
        child: evaluationScrollChild,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: inputTopSpacing),
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: inputCardHorizontalPadding),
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
                      child: inputCard,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (inputActions != null) inputActions!,
        SizedBox(height: inputBottomPadding),
      ],
    );
  }
}
