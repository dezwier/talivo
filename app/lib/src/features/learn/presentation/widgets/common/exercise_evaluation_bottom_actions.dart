import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';

/// Evaluation-phase bottom actions: full-width Next on success, or 1/3 + 2/3
/// Mark-as-correct / Next split on failure.
class ExerciseEvaluationBottomActions extends StatelessWidget {
  const ExerciseEvaluationBottomActions({
    super.key,
    required this.visible,
    required this.interactive,
    required this.showMarkAsCorrect,
    required this.markAsCorrectSelected,
    required this.onMarkAsCorrectPressed,
    required this.onNextPressed,
    this.nextLabel = 'Next',
    this.nextIcon = Icons.arrow_forward,
  });

  final bool visible;
  final bool interactive;
  final bool showMarkAsCorrect;
  final bool markAsCorrectSelected;
  final VoidCallback onMarkAsCorrectPressed;
  final VoidCallback onNextPressed;
  final String nextLabel;
  final IconData nextIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final child = showMarkAsCorrect
        ? Row(
            children: [
              Expanded(
                flex: 1,
                child: SizedBox(
                  height: kExerciseNextButtonHeight,
                  child: FilledButton.tonal(
                    onPressed: onMarkAsCorrectPressed,
                    style: FilledButton.styleFrom(
                      backgroundColor: markAsCorrectSelected
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.surfaceContainerHigh,
                      foregroundColor: markAsCorrectSelected
                          ? theme.colorScheme.onPrimaryContainer
                          : theme.colorScheme.onSurfaceVariant,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(
                      'Mark as correct',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: ExerciseNextButton(
                  onPressed: onNextPressed,
                  label: nextLabel,
                  icon: nextIcon,
                ),
              ),
            ],
          )
        : ExerciseNextButton(
            onPressed: onNextPressed,
            label: nextLabel,
            icon: nextIcon,
          );

    return SizedBox(
      height: kExerciseNextButtonHeight,
      child: Opacity(
        opacity: visible ? 1 : 0,
        child: IgnorePointer(
          ignoring: !interactive,
          child: child,
        ),
      ),
    );
  }
}
