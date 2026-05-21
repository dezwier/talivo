import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';

/// Evaluation-phase bottom actions: full-width Next on success, or checkbox +
/// Next split on failure.
class ExerciseEvaluationBottomActions extends StatelessWidget {
  const ExerciseEvaluationBottomActions({
    super.key,
    required this.showMarkAsCorrect,
    required this.markAsCorrectVisible,
    required this.markAsCorrectInteractive,
    required this.nextVisible,
    required this.nextInteractive,
    required this.markAsCorrectSelected,
    required this.onMarkAsCorrectPressed,
    required this.onNextPressed,
    this.nextLabel = 'Next',
    this.nextIcon = Icons.arrow_forward,
  });

  final bool showMarkAsCorrect;
  final bool markAsCorrectVisible;
  final bool markAsCorrectInteractive;
  final bool nextVisible;
  final bool nextInteractive;
  final bool markAsCorrectSelected;
  final VoidCallback onMarkAsCorrectPressed;
  final VoidCallback onNextPressed;
  final String nextLabel;
  final IconData nextIcon;

  Widget _buildMarkAsCorrectCheckbox(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: kExerciseNextButtonHeight,
      child: Row(
        children: [
          Checkbox(
            value: markAsCorrectSelected,
            onChanged: markAsCorrectInteractive
                ? (_) => onMarkAsCorrectPressed()
                : null,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: markAsCorrectInteractive ? onMarkAsCorrectPressed : null,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Mark as correct',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNextButton() {
    return ExerciseNextButton(
      onPressed: nextInteractive ? onNextPressed : null,
      label: nextLabel,
      icon: nextIcon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final showMark = showMarkAsCorrect && markAsCorrectVisible;
    final showNext = nextVisible;
    final anyVisible = showMark || showNext;

    final Widget child;
    if (showMark && showNext) {
      child = Row(
        children: [
          Expanded(
            flex: 2,
            child: _buildMarkAsCorrectCheckbox(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: _buildNextButton(),
          ),
        ],
      );
    } else if (showMark) {
      child = _buildMarkAsCorrectCheckbox(context);
    } else {
      child = _buildNextButton();
    }

    return SizedBox(
      height: kExerciseNextButtonHeight,
      child: Opacity(
        opacity: anyVisible ? 1 : 0,
        child: IgnorePointer(
          ignoring: !anyVisible,
          child: child,
        ),
      ),
    );
  }
}
