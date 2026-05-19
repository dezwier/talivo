import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/discovery_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/discovery_summary_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_info_image_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_audio_image_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_image_info_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_image_audio_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_description_phrase_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_phrase_description_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/scaffold_from_image_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/close_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_free_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/swipe_exercise_widget.dart';

/// Base widget that routes to specific exercise type widgets
class ExerciseWidget extends StatelessWidget {
  final Exercise exercise;
  final String? nativeLanguage;
  final String? learningLanguage;
  final bool autoPlay;
  final VoidCallback onComplete; // Called when exercise is completed
  final GlobalKey?
      matchImageAudioKey; // For accessing matchImageAudio widget state
  final Function(Exercise exercise)? onExerciseStart;
  final Function(Exercise exercise, ExerciseOutcome outcome,
      {int? hintCount, String? failureReason})? onExerciseComplete;
  final Future<void> Function({
    required int lemmaId,
    required String audioPath,
  })? onDiscoveryAudioBackfilled;
  final Future<void> Function({
    required int conceptId,
    required String imageUrl,
  })? onDiscoveryImageBackfilled;
  final ValueChanged<bool>? onMatchImageAudioCanSubmitChanged;
  final LessonScenario? lessonScenario;

  const ExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
    this.matchImageAudioKey,
    this.onExerciseStart,
    this.onExerciseComplete,
    this.onDiscoveryAudioBackfilled,
    this.onDiscoveryImageBackfilled,
    this.onMatchImageAudioCanSubmitChanged,
    this.lessonScenario,
  });

  @override
  Widget build(BuildContext context) {
    switch (exercise.type) {
      case ExerciseType.discovery:
        return DiscoveryExerciseWidget(
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          autoPlay: autoPlay,
          onComplete: onComplete,
          onLemmaAudioBackfilled: onDiscoveryAudioBackfilled,
          onConceptImageBackfilled: onDiscoveryImageBackfilled,
        );
      case ExerciseType.summary:
        return DiscoverySummaryExerciseWidget(
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          autoPlay: autoPlay,
          onComplete: onComplete,
        );
      case ExerciseType.matchInfoImage:
        // Use a unique key that includes exercise ID and concept ID to ensure widget recreation
        final conceptIdMatchInfo = exercise.concept.conceptId;
        return MatchInfoImageExerciseWidget(
          key: ValueKey('matchInfoImage_${exercise.id}_${conceptIdMatchInfo}'),
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          autoPlay: autoPlay,
          onComplete: onComplete,
          onExerciseStart: onExerciseStart,
          onExerciseComplete: onExerciseComplete,
        );
      case ExerciseType.matchAudioImage:
        // Use a unique key that includes exercise ID and concept ID to ensure widget recreation
        final conceptIdMatchAudio = exercise.concept.conceptId;
        return MatchAudioImageExerciseWidget(
          key:
              ValueKey('matchAudioImage_${exercise.id}_${conceptIdMatchAudio}'),
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          autoPlay: autoPlay,
          onComplete: onComplete,
          onExerciseStart: onExerciseStart,
          onExerciseComplete: onExerciseComplete,
          onLemmaAudioBackfilled: onDiscoveryAudioBackfilled,
        );
      case ExerciseType.matchImageInfo:
        // Use a unique key that includes exercise ID and concept ID to ensure widget recreation
        final conceptIdMatchImageInfo = exercise.concept.conceptId;
        return MatchImageInfoExerciseWidget(
          key: ValueKey(
              'matchImageInfo_${exercise.id}_${conceptIdMatchImageInfo}'),
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          autoPlay: autoPlay,
          onComplete: onComplete,
          onExerciseStart: onExerciseStart,
          onExerciseComplete: onExerciseComplete,
          onLemmaAudioBackfilled: onDiscoveryAudioBackfilled,
        );
      case ExerciseType.matchImageAudio:
        // Use a unique key that includes exercise ID and concept ID to ensure widget recreation
        // Use provided GlobalKey if available, otherwise use ValueKey
        final conceptIdMatchImageAudio = exercise.concept.conceptId;
        return MatchImageAudioExerciseWidget(
          key: matchImageAudioKey ??
              ValueKey(
                  'matchImageAudio_${exercise.id}_${conceptIdMatchImageAudio}'),
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          autoPlay: autoPlay,
          onComplete: onComplete,
          onExerciseStart: onExerciseStart,
          onExerciseComplete: onExerciseComplete,
          onLemmaAudioBackfilled: onDiscoveryAudioBackfilled,
          onCanSubmitChanged: onMatchImageAudioCanSubmitChanged,
        );
      case ExerciseType.matchDescriptionPhrase:
        // Use a unique key that includes exercise ID and concept ID to ensure widget recreation
        final conceptIdMatchDescriptionPhrase = exercise.concept.conceptId;
        return MatchDescriptionPhraseExerciseWidget(
          key: ValueKey(
              'matchDescriptionPhrase_${exercise.id}_${conceptIdMatchDescriptionPhrase}'),
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          autoPlay: autoPlay,
          onComplete: onComplete,
          onExerciseStart: onExerciseStart,
          onExerciseComplete: onExerciseComplete,
          onLemmaAudioBackfilled: onDiscoveryAudioBackfilled,
        );
      case ExerciseType.matchPhraseDescription:
        // Use a unique key that includes exercise ID and concept ID to ensure widget recreation
        final conceptIdMatchPhraseDescription = exercise.concept.conceptId;
        return MatchPhraseDescriptionExerciseWidget(
          key: ValueKey(
              'matchPhraseDescription_${exercise.id}_${conceptIdMatchPhraseDescription}'),
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          autoPlay: autoPlay,
          onComplete: onComplete,
          onExerciseStart: onExerciseStart,
          onExerciseComplete: onExerciseComplete,
          onLemmaAudioBackfilled: onDiscoveryAudioBackfilled,
        );
      case ExerciseType.scaffoldFromImage:
        // Use a unique key that includes exercise ID and concept ID to ensure widget recreation
        final conceptIdScaffoldFromImage = exercise.concept.conceptId;
        return ScaffoldFromImageExerciseWidget(
          key: ValueKey(
              'scaffoldFromImage_${exercise.id}_${conceptIdScaffoldFromImage}'),
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          autoPlay: autoPlay,
          onComplete: onComplete,
          onExerciseStart: onExerciseStart,
          onExerciseComplete: onExerciseComplete,
          onLemmaAudioBackfilled: onDiscoveryAudioBackfilled,
        );
      case ExerciseType.closeExercise:
        // Use a unique key that includes exercise ID and concept ID to ensure widget recreation
        final conceptIdCloseExercise = exercise.concept.conceptId;
        final learningLemmaClose =
            exercise.concept['learning_lemma'] as Map<String, dynamic>?;
        final scriptIdentityClose =
            learningLemmaClose?['script_id'] ?? learningLemmaClose?['id'];
        return CloseExerciseWidget(
          key: ValueKey(
              'closeExercise_${exercise.id}_${conceptIdCloseExercise}_${scriptIdentityClose ?? 'noScript'}'),
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          autoPlay: autoPlay,
          onComplete: onComplete,
          onExerciseStart: onExerciseStart,
          onExerciseComplete: onExerciseComplete,
          onLemmaAudioBackfilled: onDiscoveryAudioBackfilled,
        );
      case ExerciseType.closeFreeExercise:
        final conceptIdClozeFree = exercise.concept.conceptId;
        final learningLemmaClozeFree =
            exercise.concept['learning_lemma'] as Map<String, dynamic>?;
        final scriptIdentityClozeFree = learningLemmaClozeFree?['script_id'] ??
            learningLemmaClozeFree?['id'];
        return ClozeFreeExerciseWidget(
          key: ValueKey(
              'clozeFree_${exercise.id}_${conceptIdClozeFree}_${scriptIdentityClozeFree ?? 'noScript'}'),
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          autoPlay: autoPlay,
          onComplete: onComplete,
          onExerciseStart: onExerciseStart,
          onExerciseComplete: onExerciseComplete,
          onLemmaAudioBackfilled: onDiscoveryAudioBackfilled,
        );
      case ExerciseType.swipeExercise:
        return SwipeExerciseWidget(
          key: ValueKey('swipe_${exercise.id}'),
          exercise: exercise,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          onComplete: onComplete,
          onExerciseStart: onExerciseStart,
          onExerciseComplete: onExerciseComplete,
        );
    }
  }
}
