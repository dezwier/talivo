import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';
import 'package:archipelago/src/features/symbols/presentation/controllers/symbol_lesson_controller.dart';

/// A symbols lesson on screen in the Learn tab's lesson widgets: its exercises in the carousel,
/// then the report with its symbols.
class SymbolLessonView extends StatelessWidget {
  const SymbolLessonView({
    super.key,
    required this.controller,
    required this.onFinish,
    required this.onDismiss,
    required this.onReportDone,
  });

  final SymbolLessonController controller;
  final VoidCallback onFinish;
  final VoidCallback onDismiss;
  final VoidCallback onReportDone;

  @override
  Widget build(BuildContext context) {
    if (controller.showReport) {
      return LessonReportCardWidget(
        performances: const [],
        exercises: controller.exercises,
        symbolAnswers: controller.symbolAnswers,
        symbolBoard: controller.board,
        nativeLanguageCode: controller.nativeLanguage,
        learningLanguageCode: controller.learningLanguage,
        onDone: onReportDone,
      );
    }
    final scenario = controller.kind?.scenario;
    return ExerciseCarouselWidget(
      exercises: controller.exercises,
      currentIndex: controller.index,
      nativeLanguage: controller.nativeLanguage,
      learningLanguage: controller.learningLanguage,
      lessonScenario: scenario,
      lessonScenarioLabel: scenario == null ? null : LessonScenarioRegistry.configFor(scenario).displayName,
      onPrevious: controller.previous,
      onNext: controller.next,
      onFinish: onFinish,
      onDismiss: onDismiss,
      onExerciseStart: controller.startExerciseTracking,
      onExerciseComplete: controller.completeExerciseTracking,
    );
  }
}
