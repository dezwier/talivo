import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseHubActions extends StatelessWidget {
  const CourseHubActions({
    super.key,
    required this.learnCount,
    required this.onLearn,
    required this.onPractice,
    this.isLearnStarting = false,
    this.isPracticeStarting = false,
  });

  final int learnCount;
  final VoidCallback? onLearn;
  final VoidCallback? onPractice;
  final bool isLearnStarting;
  final bool isPracticeStarting;

  static const _rowSpacing = 10.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isAnyStarting = isLearnStarting || isPracticeStarting;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LearnHubActionButton(
            key: const ValueKey<String>('course-learn'),
            icon: Icons.view_carousel_rounded,
            title: l10n.learnStartNewCards,
            subtitle: l10n.courseLearnSmallPrint,
            count: learnCount,
            tintColor: LearnHubActionButton.learnTint,
            onPressed: isAnyStarting ? null : onLearn,
            isStarting: isLearnStarting,
          ),
          const SizedBox(height: _rowSpacing),
          LearnHubActionButton(
            key: const ValueKey<String>('course-practice'),
            icon: Icons.fitness_center_rounded,
            title: l10n.learnStartPracticeLearnedCards,
            subtitle: l10n.coursePracticeSmallPrint(
              kCoursePracticeQuizSampleSize,
            ),
            tintColor: LearnHubActionButton.practiceTint,
            onPressed: isAnyStarting ? null : onPractice,
            isStarting: isPracticeStarting,
          ),
        ],
      ),
    );
  }
}
