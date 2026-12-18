import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/clear_of_bottom_bar.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';

/// The running lesson on the Learn tab: its exercises in the carousel.
class LearnLessonView extends StatelessWidget {
  const LearnLessonView({
    super.key,
    required this.controller,
    required this.onFinish,
    required this.onDismiss,
  });

  final LearnController controller;
  final VoidCallback onFinish;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) =>
      // Its buttons stay above Apple's floating tab bar.
      ClearOfBottomBar(child: Builder(builder: _content));

  Widget _content(BuildContext context) {
    return ExerciseCarouselWidget(
      exercises: controller.exercises,
      currentIndex: controller.currentLessonIndex,
      nativeLanguage: controller.nativeLanguage,
      learningLanguage: controller.learningLanguage,
      lessonScenario: controller.activeLessonScenario,
      lessonScenarioLabel: controller.activeLessonScenarioLabel,
      onPrevious: controller.previousCard,
      onNext: controller.nextCard,
      onFinish: onFinish,
      onDismiss: onDismiss,
      onExerciseStart: controller.startExerciseTracking,
      onExerciseComplete: controller.completeExerciseTracking,
      onDiscoveryAudioBackfilled: ({
        required int lemmaId,
        required String audioPath,
      }) async {
        controller.backfillLemmaAudioInLesson(
          lemmaId: lemmaId,
          audioPath: audioPath,
        );
      },
      onDiscoveryImageBackfilled: ({
        required int conceptId,
        required String imageUrl,
      }) async {
        controller.backfillConceptImageInLesson(
          conceptId: conceptId,
          imageUrl: imageUrl,
        );
      },
    );
  }
}
