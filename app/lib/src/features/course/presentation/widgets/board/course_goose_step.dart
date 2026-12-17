import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_category_visuals.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

part 'course_goose_step_chrome.dart';

/// One stop of the goose board: a token for a category's cards (its icon), or for a practice of
/// the stops before it (the shuffle, in the practice colour), with its name and progress below.
///
/// The path is walked in order. A done stop is gold with a check (a learn stop with its cards all
/// added, a practice stop with them all practised); the stop to go to next ([isHere]) is raised,
/// green for a learn stop and blue for a practice stop, with a "Next" chip that starts its lesson
/// ([onContinue]). A stop after it ([locked]) is faded with a lock and says so when tapped; a stop
/// with no made card yet is faded. Any other tap opens the stop ([onOpen]).
class CourseGooseStep extends StatelessWidget {
  const CourseGooseStep({
    super.key,
    required this.stop,
    required this.center,
    required this.boardWidth,
    required this.isHere,
    required this.onOpen,
    this.locked = false,
    this.newCount = 0,
    this.practiceCount = 0,
    this.onContinue,
  });

  final CourseStop stop;
  final Offset center;
  final double boardWidth;
  final bool isHere;
  final ValueChanged<CourseStop> onOpen;

  /// After the stop to go to next: it waits for it.
  final bool locked;

  /// How many cards the next New lesson brings, for the "Next" chip of a learn stop.
  final int newCount;

  /// How many cards the practice asks, for the "Next" chip of a practice stop.
  final int practiceCount;
  final VoidCallback? onContinue;

  static String stepKey(String stopKey) => 'course-stop-$stopKey';

  static String labelKey(String stopKey) => 'course-stop-label-$stopKey';

  static String progressKey(String stopKey) => 'course-stop-progress-$stopKey';

  static String dueKey(String stopKey) => 'course-stop-due-$stopKey';

  static const continueKey = 'course-continue';

  /// A practice of no made card has nothing to ask.
  bool get _closed => locked || (stop.isPractice && stop.isComingSoon);

  void _onTap(BuildContext tapContext) {
    final l10n = AppLocalizations.of(tapContext)!;
    if (_closed) {
      AppSnackbar.showNeutralAt(tapContext, message: locked ? l10n.courseStopLocked : l10n.courseStopCardComingSoon);
      return;
    }
    onOpen(stop);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label = courseStopLabel(stop, l10n);
    final faded = locked || stop.isComingSoon;
    final here = isHere && !faded;
    final size = here ? kCourseGooseCurrentStepSize : kCourseGooseStepSize;
    const tuck = kCourseGooseContinueTuck;
    final nodeLeft = center.dx - size / 2;
    final nodeTop = center.dy - size / 2;
    final continueOnRight = center.dx < boardWidth / 2;
    final continueWidth = continueOnRight
        ? (boardWidth - (center.dx + size / 2 - tuck) - 10).clamp(176.0, 236.0)
        : (center.dx - size / 2 + tuck - 8).clamp(176.0, 236.0);
    final continueLeft = continueOnRight ? center.dx + size / 2 - tuck : center.dx - size / 2 - continueWidth + tuck;
    final tone = _StepTone.of(
      isHere: here,
      isComplete: stop.isDone,
      locked: locked,
      faded: faded,
      practice: stop.isPractice,
      brightness: Theme.of(context).brightness,
    );
    final total = stop.contentCards.length;
    final progress = stop.isPractice ? '${stop.practicedCount}/$total' : '${stop.deckCount}/${stop.cards.length}';
    final semantics = stop.isPractice
        ? l10n.courseStopPracticeProgress(stop.practicedCount, total)
        : l10n.courseStopProgress(stop.deckCount, stop.cards.length);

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
                  nextLabel: l10n.courseNextStop,
                  articleTitle: label,
                  articleSubtitle: stop.isPractice
                      ? (practiceCount > 0 ? l10n.courseLessonPracticeDeck(practiceCount) : '')
                      : (newCount > 0 ? l10n.courseStopNewCards(newCount) : ''),
                  tuckedFromLeft: continueOnRight,
                  practice: stop.isPractice,
                  onPressed: onContinue,
                ),
              ),
            ),
          Positioned(
            left: nodeLeft,
            top: nodeTop,
            child: AppSnackbarAnchor(
              child: _StepNode(
                nodeKey: stepKey(stop.key),
                icon: courseStopIcon(stop),
                showCheck: stop.isDone,
                showDue: !stop.isPractice && stop.hasDue,
                showLock: locked,
                dueKey: dueKey(stop.key),
                label: '$label, $semantics',
                size: size,
                tone: tone,
                locked: _closed,
                isHere: here,
                isSelected: false,
                onOpen: () => onOpen(stop),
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
                    labelKey: labelKey(stop.key),
                    detail: progress,
                    detailKey: progressKey(stop.key),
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

/// A stop's token alone, as the board draws it (done, current, locked, due), at [size]: for the
/// hub's path strip. It does not react to taps.
class CourseGooseStopToken extends StatelessWidget {
  const CourseGooseStopToken({super.key, required this.stop, required this.isHere, this.locked = false, required this.size});

  final CourseStop stop;
  final bool isHere;
  final bool locked;
  final double size;

  @override
  Widget build(BuildContext context) {
    final faded = locked || stop.isComingSoon;
    return SizedBox.square(
      dimension: size,
      child: _StepNode(
        nodeKey: 'course-token-${stop.key}',
        icon: courseStopIcon(stop),
        showCheck: stop.isDone,
        showDue: !stop.isPractice && stop.hasDue,
        showLock: locked,
        label: courseStopLabel(stop, AppLocalizations.of(context)!),
        size: size,
        tone: _StepTone.of(
          isHere: isHere && !faded,
          isComplete: stop.isDone,
          locked: locked,
          faded: faded,
          practice: stop.isPractice,
          brightness: Theme.of(context).brightness,
        ),
        locked: true,
        isHere: isHere && !faded,
        isSelected: false,
        onOpen: () {},
        onLockedTap: null,
      ),
    );
  }
}
