import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseHubActions extends StatelessWidget {
  const CourseHubActions({
    super.key,
    required this.nextLessonSubtitle,
    required this.onLearn,
    required this.onPractice,
    this.isLearnStarting = false,
    this.isPracticeStarting = false,
  });

  static const _rowSpacing = 10.0;
  static const _horizontalPadding = 12.0;
  static const _verticalPadding = 8.0;

  /// Height of the two stacked hub buttons, including padding.
  static const contentHeight = _verticalPadding +
      LearnHubActionButton.height +
      _rowSpacing +
      LearnHubActionButton.height +
      _verticalPadding;

  final String nextLessonSubtitle;
  final VoidCallback? onLearn;
  final VoidCallback? onPractice;
  final bool isLearnStarting;
  final bool isPracticeStarting;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isAnyStarting = isLearnStarting || isPracticeStarting;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: _horizontalPadding,
        vertical: _verticalPadding,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LearnHubActionButton(
            key: const ValueKey<String>('course-learn'),
            icon: Icons.view_carousel_rounded,
            title: l10n.courseNextLesson,
            subtitle: nextLessonSubtitle,
            tintColor: LearnHubActionButton.learnTint,
            onPressed: isAnyStarting ? null : onLearn,
            isStarting: isLearnStarting,
          ),
          const SizedBox(height: _rowSpacing),
          LearnHubActionButton(
            key: const ValueKey<String>('course-practice'),
            icon: Icons.fitness_center_rounded,
            title: l10n.learnStartPracticeLearnedCards,
            subtitle: l10n.coursePracticeSmallPrint,
            tintColor: LearnHubActionButton.practiceTint,
            onPressed: isAnyStarting ? null : onPractice,
            isStarting: isPracticeStarting,
          ),
        ],
      ),
    );
  }
}
