import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_category_visuals.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

part 'course_goose_step_chrome.dart';

/// One square of the goose board: a token for one theory card with its title below.
///
/// A card not made yet is faded and says "coming soon" when tapped; any other square opens its
/// card. The square to go to next ([isHere]) is raised, green and has a "Next card" chip that
/// starts the next lesson ([onContinue]); the square itself still shows the card.
class CourseGooseStep extends StatelessWidget {
  const CourseGooseStep({
    super.key,
    required this.step,
    required this.center,
    required this.boardWidth,
    required this.isHere,
    required this.onOpen,
    this.onContinue,
  });

  final CourseStep step;
  final Offset center;
  final double boardWidth;
  final bool isHere;
  final ValueChanged<CourseStep> onOpen;
  final VoidCallback? onContinue;

  static String stepKey(int id) => 'course-step-$id';

  static String labelKey(int id) => 'course-step-label-$id';

  static String dueKey(int id) => 'course-step-due-$id';

  static String binKey(int id) => 'course-step-bin-$id';

  static const continueKey = 'course-continue';

  void _onTap(BuildContext tapContext) {
    if (courseStepState(step) == CourseStepState.comingSoon) {
      AppSnackbar.showNeutralAt(
        tapContext,
        message: AppLocalizations.of(tapContext)!.theoryCardComingSoon,
      );
      return;
    }
    onOpen(step);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = courseStepState(step);
    final locked = state == CourseStepState.comingSoon;
    final label = courseStepLabel(step.title, step.name);
    final here = isHere && !locked;
    final size = here ? kCourseGooseCurrentStepSize : kCourseGooseStepSize;
    const tuck = kCourseGooseContinueTuck;
    final nodeLeft = center.dx - size / 2;
    final nodeTop = center.dy - size / 2;
    final continueOnRight = center.dx < boardWidth / 2;
    final continueWidth = continueOnRight
        ? (boardWidth - (center.dx + size / 2 - tuck) - 10).clamp(176.0, 236.0)
        : (center.dx - size / 2 + tuck - 8).clamp(176.0, 236.0);
    final continueLeft = continueOnRight
        ? center.dx + size / 2 - tuck
        : center.dx - size / 2 - continueWidth + tuck;
    final tone = _StepTone.of(
      isHere: here,
      isComplete: state != CourseStepState.fresh && !locked,
      locked: locked,
      faded: locked,
      brightness: Theme.of(context).brightness,
    );

    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (here)
            Positioned(
              left: continueLeft,
              top: nodeTop,
              height: size,
              width: continueWidth,
              child: OverflowBox(
                minHeight: 0,
                maxHeight: double.infinity,
                alignment: Alignment.centerLeft,
                child: _ContinueChip(
                  nextLabel: l10n.courseNextCard,
                  articleTitle: label,
                  articleSubtitle: '',
                  tuckedFromLeft: continueOnRight,
                  onPressed: onContinue,
                ),
              ),
            ),
          Positioned(
            left: nodeLeft,
            top: nodeTop,
            child: AppSnackbarAnchor(
              child: _StepNode(
                step: step,
                state: state,
                label: label,
                size: size,
                tone: tone,
                locked: locked,
                isHere: here,
                isSelected: false,
                onOpen: () => onOpen(step),
                onLockedTap: _onTap,
              ),
            ),
          ),
          Positioned(
            left: center.dx,
            top: nodeTop + size - 10,
            child: FractionalTranslation(
              translation: const Offset(-0.5, 0),
              child: UnconstrainedBox(
                child: AppSnackbarAnchor(
                  child: _StepLabelBadge(
                    label: label,
                    labelKey: CourseGooseStep.labelKey(step.id),
                    tone: tone,
                    onTap: _onTap,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
