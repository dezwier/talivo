import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_theory_cards_view.dart';

/// The running lesson on the Learn tab: its word exercises, then its theory cards.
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
  Widget build(BuildContext context) {
    if (controller.theory.isActive) {
      return LessonTheoryCardsView(
        cards: controller.theory.cards,
        onAnswer: controller.theory.addAnswer,
        onFinished: onFinish,
        onDismiss: onDismiss,
      );
    }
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
